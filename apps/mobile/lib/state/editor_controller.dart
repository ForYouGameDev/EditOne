import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../models/aspect.dart';
import '../models/clip.dart';
import '../models/export_settings.dart';
import '../services/media_probe.dart';

/// All editor state: the main-track clips, the playhead, selection, undo/redo
/// and the preview player.
///
/// Times named `...Ms` are milliseconds. "Timeline" time is after speed is
/// applied, "source" time is inside the original file.
class EditorController extends ChangeNotifier {
  List<VideoClip> _clips = [];
  final List<List<VideoClip>> _undo = [];
  final List<List<VideoClip>> _redo = [];

  String? selectedId;
  AspectOption aspect = AspectOption.original;
  double originalRatio = 16 / 9;
  ExportSettings exportSettings = const ExportSettings();

  int positionMs = 0;
  bool isPlaying = false;
  bool isLoadingMedia = false;

  VideoPlayerController? _player;
  String? _playerPath;
  int _activeIndex = -1;
  int _loadToken = 0;
  bool _advancing = false;
  Timer? _ticker;
  int _idCounter = 0;
  bool _disposed = false;

  // ------------------------------------------------------------------ reads

  List<VideoClip> get clips => List.unmodifiable(_clips);
  VideoPlayerController? get player => _player;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get hasClips => _clips.isNotEmpty;

  int get totalMs => _clips.fold(0, (sum, c) => sum + c.timelineMs);

  VideoClip? get selected {
    for (final c in _clips) {
      if (c.id == selectedId) return c;
    }
    return null;
  }

  /// VideoClip under the playhead (or the last one when at the very end).
  VideoClip? get current {
    if (_clips.isEmpty) return null;
    return _clips[_locate(positionMs).index];
  }

  int clipStartMs(int index) {
    var t = 0;
    for (var i = 0; i < index; i++) {
      t += _clips[i].timelineMs;
    }
    return t;
  }

  ({int index, int offsetMs}) _locate(int ms) {
    var start = 0;
    for (var i = 0; i < _clips.length; i++) {
      final len = _clips[i].timelineMs;
      if (ms < start + len || i == _clips.length - 1) {
        return (index: i, offsetMs: (ms - start).clamp(0, len));
      }
      start += len;
    }
    return (index: 0, offsetMs: 0);
  }

  // ------------------------------------------------------------- importing

  Future<int> addMedia(List<String> paths) async {
    isLoadingMedia = true;
    notifyListeners();
    var added = 0;
    final next = [..._clips];
    for (final path in paths) {
      final info = await MediaProbe.probe(path);
      if (info == null) continue;
      if (next.isEmpty) originalRatio = info.ratio;
      next.add(VideoClip(
        id: 'c${_idCounter++}',
        path: path,
        sourceDurationMs: info.durationMs,
        hasAudio: info.hasAudio,
        isImage: info.isImage,
      ));
      added++;
    }
    isLoadingMedia = false;
    if (added > 0) {
      _commit(next, select: next.last.id);
      await seek(positionMs);
    } else {
      notifyListeners();
    }
    return added;
  }

  // -------------------------------------------------------------- playback

  Future<void> seek(int ms) async {
    if (_clips.isEmpty) return;
    positionMs = ms.clamp(0, totalMs);
    final loc = _locate(positionMs);
    final token = ++_loadToken;
    final clip = _clips[loc.index];

    // Still images have no video player – just update the active index.
    if (clip.isImage) {
      final old = _player;
      _player = null;
      _playerPath = null;
      _activeIndex = loc.index;
      await old?.dispose();
      if (token != _loadToken || _disposed) return;
      notifyListeners();
      return;
    }

    final controller = await _ensurePlayer(loc.index);
    if (token != _loadToken || controller == null || _disposed) return;
    await controller.seekTo(Duration(milliseconds: _sourceMs(loc.index, loc.offsetMs)));
    await _applyClipToPlayer();
    notifyListeners();
  }

  int _sourceMs(int index, int offsetMs) {
    final c = _clips[index];
    // Preview always plays forward; reverse is only applied on export.
    return (c.inMs + offsetMs * c.speed).round().clamp(c.inMs, c.outMs);
  }

  Future<VideoPlayerController?> _ensurePlayer(int index) async {
    final clip = _clips[index];
    if (clip.isImage) {
      _activeIndex = index;
      return null;
    }
    if (_player != null && _playerPath == clip.path) {
      _activeIndex = index;
      return _player;
    }
    final old = _player;
    _player = null;
    _playerPath = null;
    await old?.dispose();
    final controller = VideoPlayerController.file(File(clip.path));
    try {
      await controller.initialize();
    } catch (_) {
      await controller.dispose();
      return null;
    }
    if (_disposed) {
      await controller.dispose();
      return null;
    }
    _player = controller;
    _playerPath = clip.path;
    _activeIndex = index;
    return controller;
  }

  Future<void> _applyClipToPlayer() async {
    final p = _player;
    if (p == null || _activeIndex < 0 || _activeIndex >= _clips.length) return;
    final c = _clips[_activeIndex];
    await p.setVolume(c.volume.clamp(0.0, 1.0).toDouble());
    await p.setPlaybackSpeed(c.speed.clamp(0.25, 4.0).toDouble());
  }

  Future<void> play() async {
    if (_clips.isEmpty) return;
    if (positionMs >= totalMs - 30) await seek(0);
    isPlaying = true;
    final clip = current;
    if (clip != null && !clip.isImage) {
      final p = _player;
      if (p != null) await p.play();
    }
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 33), (_) => _tick());
    notifyListeners();
  }

  Future<void> pause() async {
    isPlaying = false;
    _ticker?.cancel();
    await _player?.pause();
    notifyListeners();
  }

  Future<void> togglePlay() => isPlaying ? pause() : play();

  Future<void> _tick() async {
    if (!isPlaying || _advancing || _activeIndex < 0 || _activeIndex >= _clips.length) return;
    final clip = _clips[_activeIndex];

    // Still-image clips: advance the playhead with a wall-clock ticker.
    if (clip.isImage) {
      positionMs = (positionMs + 33).clamp(0, totalMs);
      final loc = _locate(positionMs);
      if (loc.index != _activeIndex) {
        _advancing = true;
        try {
          await seek(positionMs);
          if (isPlaying && current != null && !current!.isImage) {
            await _player?.play();
          }
        } finally {
          _advancing = false;
        }
      } else if (positionMs >= totalMs) {
        await pause();
      } else {
        notifyListeners();
      }
      return;
    }

    final p = _player;
    if (p == null) return;
    final pos = (await p.position)?.inMilliseconds ?? 0;
    if (!isPlaying || _disposed) return;
    final local = ((pos - clip.inMs) / clip.speed).round();
    if (pos >= clip.outMs - 20 || local >= clip.timelineMs) {
      _advancing = true;
      try {
        if (_activeIndex + 1 < _clips.length) {
          await seek(clipStartMs(_activeIndex + 1));
          if (isPlaying) {
            final next = current;
            if (next != null && !next.isImage) await _player?.play();
          }
        } else {
          positionMs = totalMs;
          await pause();
        }
      } finally {
        _advancing = false;
      }
      return;
    }
    positionMs = clipStartMs(_activeIndex) + local.clamp(0, clip.timelineMs);
    notifyListeners();
  }

  // ------------------------------------------------------------- selection

  void select(String? id) {
    selectedId = id;
    notifyListeners();
  }

  // ---------------------------------------------------------------- editing

  void _commit(List<VideoClip> next, {String? select}) {
    _undo.add(_clips);
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
    _clips = next;
    if (select != null) selectedId = select;
    if (selectedId != null && !_clips.any((c) => c.id == selectedId)) {
      selectedId = null;
    }
    positionMs = positionMs.clamp(0, totalMs);
    notifyListeners();
    unawaited(_applyClipToPlayer());
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_clips);
    _clips = _undo.removeLast();
    positionMs = positionMs.clamp(0, totalMs);
    notifyListeners();
    unawaited(seek(positionMs));
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_clips);
    _clips = _redo.removeLast();
    positionMs = positionMs.clamp(0, totalMs);
    notifyListeners();
    unawaited(seek(positionMs));
  }

  /// Applies [change] to the selected clip (one undo step).
  void updateSelected(VideoClip Function(VideoClip c) change) {
    final id = selectedId;
    if (id == null) return;
    _commit([for (final c in _clips) c.id == id ? change(c) : c]);
  }

  /// Splits the clip under the playhead in two. Returns false if the playhead
  /// is too close to a clip edge.
  bool split() {
    if (_clips.isEmpty) return false;
    final loc = _locate(positionMs);
    final c = _clips[loc.index];
    const minPiece = 100; // ms on the timeline
    if (loc.offsetMs < minPiece || c.timelineMs - loc.offsetMs < minPiece) {
      return false;
    }
    final delta = (loc.offsetMs * c.speed).round();
    final VideoClip first;
    final VideoClip second;
    if (c.reversed) {
      // Reversed: the timeline-first piece plays the END of the trimmed range.
      final cut = c.outMs - delta;
      first = c.copyWith(id: 'c${_idCounter++}', inMs: cut);
      second = c.copyWith(id: 'c${_idCounter++}', outMs: cut);
    } else {
      final cut = c.inMs + delta;
      first = c.copyWith(id: 'c${_idCounter++}', outMs: cut);
      second = c.copyWith(id: 'c${_idCounter++}', inMs: cut);
    }
    final next = [..._clips]..replaceRange(loc.index, loc.index + 1, [first, second]);
    _commit(next, select: second.id);
    return true;
  }

  void deleteSelected() {
    final id = selectedId;
    if (id == null) return;
    _commit(_clips.where((c) => c.id != id).toList());
    unawaited(_afterStructureChange());
  }

  void duplicateSelected() {
    final i = _clips.indexWhere((c) => c.id == selectedId);
    if (i < 0) return;
    final copy = _clips[i].copyWith(id: 'c${_idCounter++}');
    _commit([..._clips]..insert(i + 1, copy), select: copy.id);
  }

  void setAspect(AspectOption a) {
    aspect = a;
    notifyListeners();
  }

  void setExportSettings(ExportSettings s) {
    exportSettings = s;
    notifyListeners();
  }

  Future<void> _afterStructureChange() async {
    if (_clips.isEmpty) {
      await pause();
      final old = _player;
      _player = null;
      _playerPath = null;
      _activeIndex = -1;
      notifyListeners();
      await old?.dispose();
      return;
    }
    await seek(positionMs);
  }

  @override
  void dispose() {
    _disposed = true;
    _ticker?.cancel();
    _player?.dispose();
    super.dispose();
  }
}
