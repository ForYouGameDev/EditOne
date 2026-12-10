import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:video_player/video_player.dart';

import '../models/aspect.dart';
import '../models/clip.dart';
import '../models/export_settings.dart';
import '../models/effect_stack.dart';
import '../models/project.dart';
import '../models/picked_media.dart';
import '../services/media_probe.dart';
import '../services/photo_service.dart';
import '../services/project_store.dart';
import '../services/thumbnail_service.dart';

/// Multi-track editor state: project model, playhead, selection, undo/redo,
/// keyframes and the preview player.
///
/// Times named `...Ms` are milliseconds.
class EditorController extends ChangeNotifier {
  EditorController({Project? project})
      : _project = project ??
            Project.empty(id: 'p${DateTime.now().millisecondsSinceEpoch}');

  Project _project;
  final List<Project> _undo = [];
  final List<Project> _redo = [];
  final ProjectStore _store = const ProjectStore();

  String? selectedId;
  String? selectedTrackId;

  int positionMs = 0;
  bool isPlaying = false;
  bool isLoadingMedia = false;
  bool isSaving = false;

  /// True while a video is being opened for the preview.
  bool previewLoading = false;

  /// True when the current video could not be opened by the player.
  bool previewFailed = false;

  /// Which keyframe property graph is open in the UI (null = closed).
  KeyProp? activeKeyProp;

  VideoPlayerController? _player;
  String? _playerPath;
  int _loadToken = 0;
  bool _advancing = false;
  Timer? _ticker;
  Timer? _autosave;
  int _idCounter = 0;
  bool _disposed = false;

  // ------------------------------------------------------------------ reads

  Project get project => _project;
  List<EditorTrack> get tracks => _project.tracks;
  List<TimelineClip> get clips => _project.mainClips;
  VideoPlayerController? get player => _player;
  bool get canUndo => _undo.isNotEmpty;
  bool get canRedo => _redo.isNotEmpty;
  bool get hasClips => clips.isNotEmpty;
  AspectOption get aspect => _project.aspect;
  double get originalRatio => _project.originalRatio;
  ExportSettings get exportSettings => _project.exportSettings;
  int get totalMs => _project.totalMs;

  TimelineClip? get selected {
    for (final t in _project.tracks) {
      for (final c in t.clips) {
        if (c.id == selectedId) return c;
      }
    }
    return null;
  }

  TimelineClip? get current {
    final list = clips;
    if (list.isEmpty) return null;
    for (final c in list) {
      if (positionMs >= c.timelineStartMs && positionMs < c.timelineEndMs) {
        return c;
      }
    }
    // Past the end → last clip.
    return list.last;
  }

  EditorTrack? trackById(String id) {
    for (final t in _project.tracks) {
      if (t.id == id) return t;
    }
    return null;
  }

  EditorTrack get videoTrack =>
      _project.tracks.firstWhere((t) => t.type == TrackType.video,
          orElse: () => _project.tracks.first);

  EditorTrack get effectTrack =>
      _project.tracks.firstWhere((t) => t.type == TrackType.effect,
          orElse: () => _project.tracks.first);

  // ------------------------------------------------------------- importing

  /// Imports picked videos/photos onto the main track. Never leaves the UI in
  /// a "loading" state: every file is wrapped in try/catch + a timeout, and the
  /// flag is always reset. Returns how many files were added.
  Future<int> addMedia(List<PickedMedia> picked) async {
    isLoadingMedia = true;
    notifyListeners();
    var added = 0;
    try {
      final assets = [..._project.assets];
      final videoClips = [...videoTrack.clips];
      var cursor = videoClips.isEmpty
          ? 0
          : videoClips.map((c) => c.timelineEndMs).reduce((a, b) => a > b ? a : b);

      for (final item in picked) {
        try {
          String path = item.path;
          int durationMs;
          int width;
          int height;
          bool hasAudio = false;
          final bool isImage;

          if (item.isPhoto || _looksLikeImage(item.path)) {
            final photo = await PhotoService.prepare(item.path)
                .timeout(const Duration(seconds: 30), onTimeout: () => null);
            if (photo == null) continue;
            path = photo.path;
            width = photo.width;
            height = photo.height;
            durationMs = MediaProbe.defaultImageDurationMs;
            isImage = true;
          } else {
            final info = await MediaProbe.probe(item.path)
                .timeout(const Duration(seconds: 30), onTimeout: () => null);
            if (info == null) continue;
            width = info.width;
            height = info.height;
            durationMs = info.durationMs;
            hasAudio = info.hasAudio;
            isImage = info.isImage;
          }

          final ratio = height == 0 ? 16 / 9 : width / height;
          if (assets.isEmpty && videoClips.isEmpty) {
            _project = _project.copyWith(originalRatio: ratio);
          }
          final assetId = 'a${_idCounter++}';
          assets.add(MediaAsset(
            id: assetId,
            uri: path,
            type: isImage ? TrackType.image : TrackType.video,
            durationMs: durationMs,
            width: width,
            height: height,
            hasAudio: hasAudio,
          ));
          final clipId = 'c${_idCounter++}';
          videoClips.add(TimelineClip(
            id: clipId,
            path: path,
            assetId: assetId,
            trackId: videoTrack.id,
            timelineStartMs: cursor,
            sourceDurationMs: durationMs,
            hasAudio: hasAudio,
            isImage: isImage,
          ));
          cursor += durationMs;
          added++;
          selectedId = clipId;
          selectedTrackId = videoTrack.id;
        } catch (_) {
          // Skip a file we cannot read; the others still import.
        }
      }

      if (added > 0) {
        final vt = videoTrack.id;
        final tracks = [
          for (final t in _project.tracks)
            t.id == vt ? t.copyWith(clips: videoClips) : t,
        ];
        _commit(_project.copyWith(assets: assets, tracks: tracks));
      }
    } finally {
      isLoadingMedia = false;
      notifyListeners();
    }
    if (added > 0) {
      try {
        await seek(positionMs);
      } catch (_) {}
    }
    return added;
  }

  static bool _looksLikeImage(String path) {
    final l = path.toLowerCase();
    return const ['.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif', '.bmp', '.gif']
        .any(l.endsWith);
  }

  // ---------------------------------------------------------- effects layer

  /// Effects on the Effects layer (own timeline track), ordered by start.
  List<TimelineClip> get effectClips => _project.effectClips;

  /// Effect clips active at [ms].
  List<TimelineClip> effectsAt(int ms) => [
        for (final e in _project.effectClips)
          if (ms >= e.timelineStartMs && ms < e.timelineEndMs) e,
      ];

  /// Places an effect from the registry on the Effects layer. Starts at the
  /// playhead and lasts [durationMs] (default 2 s), clipped to the project.
  void addEffect(String effectId, {int durationMs = 2000}) {
    final total = totalMs;
    if (total <= 0) return;
    var start = positionMs.clamp(0, total - 100).toInt();
    var dur = durationMs;
    if (start + dur > total) dur = total - start;
    if (dur < 100) {
      start = 0;
      dur = total < durationMs ? total : durationMs;
    }
    final id = 'e${_idCounter++}';
    final clip = TimelineClip(
      id: id,
      path: '',
      trackId: effectTrack.id,
      timelineStartMs: start,
      sourceDurationMs: dur,
      outMs: dur,
      isEffect: true,
      hasAudio: false,
      effectId: effectId,
    );
    final et = effectTrack.id;
    final next = [...effectTrack.clips, clip];
    final tracks = [
      for (final t in _project.tracks)
        t.id == et ? t.copyWith(clips: next) : t,
    ];
    _commit(_project.copyWith(tracks: tracks), select: id);
    selectedTrackId = et;
  }

  /// Moves/resizes an effect block. Keeps it inside [0, totalMs] of the
  /// MAIN timeline (effects never make the project longer).
  void setEffectRange(String id, {required int startMs, required int endMs}) {
    final mainEnd = _project.mainClips.isEmpty
        ? 0
        : _project.mainClips.map((c) => c.timelineEndMs).reduce((a, b) => a > b ? a : b);
    if (mainEnd <= 0) return;
    var s = startMs.clamp(0, mainEnd - 100).toInt();
    var e = endMs.clamp(s + 100, mainEnd).toInt();
    if (e - s < 100) s = e - 100;
    final dur = e - s;
    final tracks = [
      for (final t in _project.tracks)
        t.type == TrackType.effect
            ? t.copyWith(clips: [
                for (final c in t.clips)
                  c.id == id
                      ? c.copyWith(timelineStartMs: s, inMs: 0, outMs: dur, speed: 1.0)
                      : c,
              ])
            : t,
    ];
    _commit(_project.copyWith(tracks: tracks));
  }

  /// Move any clip on the timeline (video / audio / text / effect / overlay).
  void moveClip(String id, int newStartMs) {
    TimelineClip? clip;
    EditorTrack? track;
    for (final t in _project.tracks) {
      for (final c in t.clips) {
        if (c.id == id) {
          clip = c;
          track = t;
        }
      }
    }
    if (clip == null) return;
    if (track?.locked == true) return;
    if (clip.isEffect) {
      setEffectRange(id, startMs: newStartMs, endMs: newStartMs + clip.timelineMs);
      return;
    }
    final start = newStartMs.clamp(0, 1 << 30).toInt();
    final tracks = [
      for (final t in _project.tracks)
        t.copyWith(clips: [
          for (final c in t.clips)
            c.id == id ? c.copyWith(timelineStartMs: start) : c,
        ]),
    ];
    _commit(_project.copyWith(tracks: tracks));
  }

  /// Resize/trim any clip by timeline start/end.
  /// For media: adjusts source in/out. For effects/text: adjusts duration.
  void setClipRange(String id, {required int startMs, required int endMs}) {
    TimelineClip? clip;
    EditorTrack? track;
    for (final t in _project.tracks) {
      for (final c in t.clips) {
        if (c.id == id) {
          clip = c;
          track = t;
        }
      }
    }
    if (clip == null) return;
    if (track?.locked == true) return;
    if (clip.isEffect) {
      setEffectRange(id, startMs: startMs, endMs: endMs);
      return;
    }

    const minMs = 100;
    var s = startMs;
    var e = endMs;
    if (e - s < minMs) e = s + minMs;

    // How much the left edge moved on the timeline → source in shift.
    final leftDelta = s - clip.timelineStartMs;
    final rightDelta = e - clip.timelineEndMs;

    var inMs = clip.inMs;
    var outMs = clip.outMs;
    if (clip.isImage || clip.isText || clip.path.isEmpty) {
      // Synthetic duration clips: just change outMs/sourceDuration via outMs.
      final newDur = (e - s).clamp(minMs, 1 << 30);
      final tracks = [
        for (final t in _project.tracks)
          t.copyWith(clips: [
            for (final c in t.clips)
              c.id == id
                  ? c.copyWith(
                      timelineStartMs: s.clamp(0, 1 << 30),
                      inMs: 0,
                      outMs: newDur,
                      speed: 1.0,
                    )
                  : c,
          ]),
      ];
      _commit(_project.copyWith(tracks: tracks));
      return;
    }

    // Media: map timeline deltas through speed into source time.
    final srcLeft = (leftDelta * clip.speed).round();
    final srcRight = (rightDelta * clip.speed).round();
    inMs = (clip.inMs + srcLeft).clamp(0, clip.sourceDurationMs - minMs);
    outMs = (clip.outMs + srcRight).clamp(inMs + minMs, clip.sourceDurationMs);
    if (outMs - inMs < minMs) outMs = inMs + minMs;

    final tracks = [
      for (final t in _project.tracks)
        t.copyWith(clips: [
          for (final c in t.clips)
            c.id == id
                ? c.copyWith(
                    timelineStartMs: s.clamp(0, 1 << 30),
                    inMs: inMs,
                    outMs: outMs,
                  )
                : c,
        ]),
    ];
    _commit(_project.copyWith(tracks: tracks));
  }

  /// Freeze frame at playhead: grabs a JPEG of the current frame and inserts a 2s still.
  Future<void> freezeFrame({int durationMs = 2000}) async {
    final clip = selected ?? current;
    if (clip == null || clip.isEffect || clip.isText || clip.path.isEmpty) return;
    final local = (positionMs - clip.timelineStartMs).clamp(0, clip.timelineMs);
    final sourceMs =
        (clip.inMs + local * clip.speed).round().clamp(clip.inMs, clip.outMs > clip.inMs ? clip.outMs - 1 : clip.inMs);
    final framePath =
        await ThumbnailService.frameAt(clip.path, timeMs: sourceMs, height: 720);
    if (framePath == null) return;
    final id = 'c${_idCounter++}';
    final stillClip = TimelineClip(
      id: id,
      path: framePath,
      trackId: clip.trackId ?? videoTrack.id,
      timelineStartMs: positionMs,
      sourceDurationMs: durationMs,
      inMs: 0,
      outMs: durationMs,
      hasAudio: false,
      isImage: true,
    );
    final tid = stillClip.trackId!;
    final tracks = [
      for (final t in _project.tracks)
        t.id == tid ? t.copyWith(clips: [...t.clips, stillClip]) : t,
    ];
    _commit(_project.copyWith(tracks: tracks), select: id);
  }

  /// Color-based background removal (chromakey). Real AI matting needs a model;
  /// this enables export-time chromakey with presets.
  void enableRemoveBg({
    bool enabled = true,
    double hue = 120,
    double similarity = 0.12,
    double blend = 0.08,
  }) {
    updateSelected((c) => c.copyWith(
          chromaKey: ChromaKey(
            enabled: enabled,
            hue: hue,
            similarity: similarity,
            blend: blend,
          ),
        ));
  }


  // -------------------------------------------------------------- keyframes


  // ------------------------------------------------------ CapCut-style tools

  List<TimelineMarker> get markers => _project.markers;

  void addMarkerAtPlayhead({String label = ''}) {
    final id = 'm${_idCounter++}';
    final m = TimelineMarker(id: id, timeMs: positionMs, label: label);
    _commit(_project.copyWith(markers: [..._project.markers, m]));
  }

  void removeMarker(String id) {
    _commit(_project.copyWith(
      markers: _project.markers.where((m) => m.id != id).toList(),
    ));
  }

  /// CapCut-style zoom cut: scale 1 → 1.25 over 400ms at playhead on selected clip.
  void applyZoomCut() {
    final clip = selected;
    if (clip == null) return;
    final local = (positionMs - clip.timelineStartMs).clamp(0, clip.timelineMs);
    final t0 = local;
    final t1 = (local + 400).clamp(0, clip.timelineMs);
    var track = clip.trackFor(KeyProp.scale) ??
        KeyframeTrack(property: KeyProp.scale, keyframes: const []);
    var kfs = [...track.keyframes];
    void upsert(int time, double value) {
      final i = kfs.indexWhere((k) => (k.timeMs - time).abs() < 30);
      final kf = Keyframe(id: 'k${_idCounter++}', timeMs: time, value: value);
      if (i >= 0) {
        kfs[i] = kf;
      } else {
        kfs.add(kf);
      }
    }
    upsert(t0, clip.scale);
    upsert(t1, (clip.scale * 1.25).clamp(0.1, 4.0));
    kfs.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    track = track.copyWith(keyframes: kfs);
    final tracks = [
      for (final kt in clip.keyframeTracks)
        if (kt.property != KeyProp.scale) kt,
      track,
    ];
    updateSelected((c) => c.copyWith(keyframeTracks: tracks));
  }

  /// Paste multi-line captions as sequential text clips (manual auto-captions).
  void addCaptionsFromText(String body, {int eachMs = 2500}) {
    final lines = [
      for (final l in body.split(RegExp(r'[\n.]+')))
        if (l.trim().isNotEmpty) l.trim(),
    ];
    if (lines.isEmpty) return;
    var start = positionMs;
    final textClips = [...textTrack.clips];
    for (final line in lines) {
      final id = 'txt${_idCounter++}';
      textClips.add(TimelineClip(
        id: id,
        path: '',
        trackId: textTrack.id,
        timelineStartMs: start,
        sourceDurationMs: eachMs,
        outMs: eachMs,
        isText: true,
        hasAudio: false,
        titleData: TitleData(text: line, fontSize: 42),
      ));
      start += eachMs;
    }
    final tracks = [
      for (final t in _project.tracks)
        t.id == textTrack.id ? t.copyWith(clips: textClips) : t,
    ];
    _commit(_project.copyWith(tracks: tracks));
    selectedTrackId = textTrack.id;
  }

  void applyTextTemplate(String templateId) {
    final data = switch (templateId) {
      'neon' => const TitleData(
          text: 'NEON',
          fontSize: 56,
          colorArgb: 0xFF00E5FF,
          strokeArgb: 0xFF000000,
          strokeWidth: 2,
          bold: true,
        ),
      'subtitle' => const TitleData(
          text: 'Subtitle',
          fontSize: 36,
          colorArgb: 0xFFFFFFFF,
          strokeArgb: 0xFF000000,
          strokeWidth: 3,
          bold: false,
        ),
      'lower_third' => const TitleData(
          text: 'Name · Title',
          fontSize: 40,
          colorArgb: 0xFFFFFFFF,
          backgroundArgb: 0xAA000000,
          bold: true,
        ),
      'hook' => const TitleData(
          text: 'WAIT FOR IT',
          fontSize: 64,
          colorArgb: 0xFFFFFF00,
          strokeArgb: 0xFF000000,
          strokeWidth: 4,
          bold: true,
        ),
      _ => const TitleData(text: 'Title'),
    };
    if (selected?.isText == true) {
      setTitleData(data.copyWith(text: selected!.titleData?.text ?? data.text));
    } else {
      addTextClip(text: data.text);
      // Apply style to newly selected
      setTitleData(data);
    }
  }

  Future<void> addStickerFromPath(String path, {int durationMs = 3000}) async {
    final id = 'c${_idCounter++}';
    final clip = TimelineClip(
      id: id,
      path: path,
      trackId: overlayTrack.id,
      timelineStartMs: positionMs,
      sourceDurationMs: durationMs,
      outMs: durationMs,
      isImage: true,
      hasAudio: false,
    );
    final tracks = [
      for (final t in _project.tracks)
        t.id == overlayTrack.id ? t.copyWith(clips: [...t.clips, clip]) : t,
    ];
    _commit(_project.copyWith(tracks: tracks), select: id);
    selectedTrackId = overlayTrack.id;
  }

  void setAudioFades({int? fadeInMs, int? fadeOutMs}) {
    updateSelected((c) => c.copyWith(
          audioFadeInMs: fadeInMs ?? c.audioFadeInMs,
          audioFadeOutMs: fadeOutMs ?? c.audioFadeOutMs,
        ));
  }

  void toggleDenoise() {
    updateSelected((c) => c.copyWith(denoise: !c.denoise));
  }


  void setActiveKeyProp(KeyProp? prop) {
    activeKeyProp = prop;
    notifyListeners();
  }

  /// Add or update a keyframe on the selected clip at the playhead.
  void addKeyframeAtPlayhead(KeyProp prop, {double? value}) {
    final clip = selected;
    if (clip == null) return;
    final local = (positionMs - clip.timelineStartMs).clamp(0, clip.timelineMs);
    final v = value ?? clip.valueAt(prop, local);
    final existing = clip.trackFor(prop);
    final list = [...(existing?.keyframes ?? const <Keyframe>[])];
    final idx = list.indexWhere((k) => (k.timeMs - local).abs() < 40);
    if (idx >= 0) {
      list[idx] = list[idx].copyWith(value: v);
    } else {
      list.add(Keyframe(id: 'k${_idCounter++}', timeMs: local, value: v));
      list.sort((a, b) => a.timeMs.compareTo(b.timeMs));
    }
    final tracks = [
      for (final t in clip.keyframeTracks)
        if (t.property != prop) t,
      KeyframeTrack(property: prop, keyframes: list),
    ];
    updateSelected((c) => c.copyWith(keyframeTracks: tracks));
  }

  void removeKeyframe(KeyProp prop, String keyframeId) {
    final clip = selected;
    if (clip == null) return;
    final existing = clip.trackFor(prop);
    if (existing == null) return;
    final list = existing.keyframes.where((k) => k.id != keyframeId).toList();
    final tracks = [
      for (final t in clip.keyframeTracks)
        if (t.property != prop) t,
      if (list.isNotEmpty) KeyframeTrack(property: prop, keyframes: list),
    ];
    updateSelected((c) => c.copyWith(keyframeTracks: tracks));
  }

  void updateKeyframe(KeyProp prop, String keyframeId, {int? timeMs, double? value}) {
    final clip = selected;
    if (clip == null) return;
    final existing = clip.trackFor(prop);
    if (existing == null) return;
    final list = [
      for (final k in existing.keyframes)
        k.id == keyframeId ? k.copyWith(timeMs: timeMs, value: value) : k,
    ]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    final tracks = [
      for (final t in clip.keyframeTracks)
        if (t.property != prop) t,
      KeyframeTrack(property: prop, keyframes: list),
    ];
    updateSelected((c) => c.copyWith(keyframeTracks: tracks));
  }

  // -------------------------------------------------------------- playback

  Future<void> seek(int ms) async {
    if (clips.isEmpty) {
      positionMs = 0;
      notifyListeners();
      return;
    }
    positionMs = ms.clamp(0, totalMs);
    final clip = current;
    if (clip == null) {
      notifyListeners();
      return;
    }
    final token = ++_loadToken;

    if (clip.isImage || clip.isEffect) {
      previewLoading = false;
      previewFailed = false;
      final old = _player;
      _player = null;
      _playerPath = null;
      await old?.dispose();
      if (token != _loadToken || _disposed) return;
      notifyListeners();
      return;
    }

    previewLoading = _player == null || _playerPath != clip.path;
    previewFailed = false;
    if (previewLoading) notifyListeners();
    final controller = await _ensurePlayer(clip)
        .timeout(const Duration(seconds: 20), onTimeout: () => null);
    if (token != _loadToken || _disposed) return;
    previewLoading = false;
    if (controller == null) {
      previewFailed = true;
      notifyListeners();
      return;
    }
    final local = positionMs - clip.timelineStartMs;
    final sourceMs =
        (clip.inMs + local * clip.speed).round().clamp(clip.inMs, clip.outMs);
    await controller.seekTo(Duration(milliseconds: sourceMs));
    await _applyClipToPlayer(clip);
    notifyListeners();
  }

  Future<VideoPlayerController?> _ensurePlayer(TimelineClip clip) async {
    if (clip.isImage || clip.isEffect) return null;
    if (_player != null && _playerPath == clip.path) return _player;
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
    return controller;
  }

  Future<void> _applyClipToPlayer(TimelineClip c) async {
    final p = _player;
    if (p == null) return;
    final local = (positionMs - c.timelineStartMs).clamp(0, c.timelineMs);
    final vol = c.valueAt(KeyProp.volume, local).clamp(0.0, 1.0);
    await p.setVolume(vol.toDouble());
    await p.setPlaybackSpeed(c.speed.clamp(0.25, 4.0).toDouble());
  }

  Future<void> play() async {
    if (clips.isEmpty) return;
    if (positionMs >= totalMs - 30) await seek(0);
    isPlaying = true;
    final clip = current;
    if (clip != null && !clip.isImage && !clip.isEffect) {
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
    if (!isPlaying || _advancing || _disposed) return;
    final clip = current;
    if (clip == null) {
      await pause();
      return;
    }

    if (clip.isImage || clip.isEffect || _player == null) {
      positionMs = (positionMs + 33).clamp(0, totalMs);
      if (positionMs >= totalMs) {
        await pause();
      } else {
        final next = current;
        if (next != null && next.id != clip.id && !next.isImage && !next.isEffect) {
          _advancing = true;
          try {
            await seek(positionMs);
            if (isPlaying) await _player?.play();
          } finally {
            _advancing = false;
          }
        } else {
          notifyListeners();
        }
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
        final end = clip.timelineEndMs;
        if (end < totalMs) {
          await seek(end);
          if (isPlaying) {
            final n = current;
            if (n != null && !n.isImage && !n.isEffect) await _player?.play();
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
    positionMs = clip.timelineStartMs + local.clamp(0, clip.timelineMs);
    notifyListeners();
  }

  // ------------------------------------------------------------- selection

  void select(String? id, {String? trackId}) {
    selectedId = id;
    selectedTrackId = trackId;
    notifyListeners();
  }

  // ---------------------------------------------------------------- editing

  void _commit(Project next, {String? select}) {
    _undo.add(_project);
    if (_undo.length > 100) _undo.removeAt(0);
    _redo.clear();
    _project = next.copyWith(updatedAt: DateTime.now());
    if (select != null) selectedId = select;
    if (selectedId != null) {
      final stillThere = _project.tracks.any((t) => t.clips.any((c) => c.id == selectedId));
      if (!stillThere) selectedId = null;
    }
    positionMs = positionMs.clamp(0, totalMs == 0 ? 0 : totalMs);
    notifyListeners();
    _scheduleAutosave();
  }

  void _scheduleAutosave() {
    _autosave?.cancel();
    _autosave = Timer(const Duration(seconds: 2), () async {
      if (_disposed) return;
      try {
        await _store.save(_project);
      } catch (_) {}
    });
  }

  Future<void> saveNow() async {
    isSaving = true;
    notifyListeners();
    try {
      await _store.save(_project);
    } finally {
      isSaving = false;
      notifyListeners();
    }
  }

  void undo() {
    if (_undo.isEmpty) return;
    _redo.add(_project);
    _project = _undo.removeLast();
    positionMs = positionMs.clamp(0, totalMs == 0 ? 0 : totalMs);
    notifyListeners();
    unawaited(seek(positionMs));
  }

  void redo() {
    if (_redo.isEmpty) return;
    _undo.add(_project);
    _project = _redo.removeLast();
    positionMs = positionMs.clamp(0, totalMs == 0 ? 0 : totalMs);
    notifyListeners();
    unawaited(seek(positionMs));
  }

  void updateSelected(TimelineClip Function(TimelineClip c) change) {
    final id = selectedId;
    if (id == null) return;
    final tracks = [
      for (final t in _project.tracks)
        t.copyWith(clips: [
          for (final c in t.clips) c.id == id ? change(c) : c,
        ]),
    ];
    _commit(_project.copyWith(tracks: tracks));
  }

  bool split() {
    final clip = selected ?? current;
    if (clip == null || clip.isEffect) return false;
    final local = positionMs - clip.timelineStartMs;
    const minPiece = 100;
    if (local < minPiece || clip.timelineMs - local < minPiece) return false;
    final delta = (local * clip.speed).round();
    final TimelineClip first;
    final TimelineClip second;
    if (clip.reversed) {
      final cut = clip.outMs - delta;
      first = clip.copyWith(id: 'c${_idCounter++}', inMs: cut);
      second = clip.copyWith(
        id: 'c${_idCounter++}',
        outMs: cut,
        timelineStartMs: clip.timelineStartMs + first.timelineMs,
      );
    } else {
      final cut = clip.inMs + delta;
      first = clip.copyWith(id: 'c${_idCounter++}', outMs: cut);
      second = clip.copyWith(
        id: 'c${_idCounter++}',
        inMs: cut,
        timelineStartMs: clip.timelineStartMs + first.timelineMs,
      );
    }
    final trackId = clip.trackId ?? videoTrack.id;
    final tracks = [
      for (final t in _project.tracks)
        if (t.id == trackId)
          t.copyWith(clips: [
            for (final c in t.clips)
              if (c.id == clip.id) ...[first, second] else c,
          ])
        else
          t,
    ];
    _commit(_project.copyWith(tracks: tracks), select: second.id);
    return true;
  }

  void deleteSelected({bool ripple = false}) {
    final id = selectedId;
    if (id == null) return;
    TimelineClip? removed;
    for (final tr in _project.tracks) {
      for (final c in tr.clips) {
        if (c.id == id) removed = c;
      }
    }
    final tracks = [
      for (final t in _project.tracks)
        t.copyWith(clips: t.clips.where((c) => c.id != id).toList()),
    ];
    var next = _project.copyWith(tracks: tracks);
    if (ripple && removed != null && !removed.isEffect) {
      final gapStart = removed.timelineStartMs;
      final gap = removed.timelineMs;
      final tid = removed.trackId;
      next = next.copyWith(tracks: [
        for (final t in next.tracks)
          (tid == null || t.id == tid)
              ? t.copyWith(clips: [
                  for (final c in t.clips)
                    c.timelineStartMs >= gapStart + gap
                        ? c.copyWith(timelineStartMs: c.timelineStartMs - gap)
                        : c,
                ])
              : t,
      ]);
    }
    _commit(next);
    selectedId = null;
    unawaited(_afterStructureChange());
  }

  void toggleTrackMuted(String trackId) {
    final tracks = [
      for (final t in _project.tracks)
        t.id == trackId ? t.copyWith(muted: !t.muted) : t,
    ];
    _commit(_project.copyWith(tracks: tracks));
  }

  void toggleTrackHidden(String trackId) {
    final tracks = [
      for (final t in _project.tracks)
        t.id == trackId ? t.copyWith(hidden: !t.hidden) : t,
    ];
    _commit(_project.copyWith(tracks: tracks));
  }

  void toggleTrackLocked(String trackId) {
    final tracks = [
      for (final t in _project.tracks)
        t.id == trackId ? t.copyWith(locked: !t.locked) : t,
    ];
    _commit(_project.copyWith(tracks: tracks));
  }

  void flipSelected({bool horizontal = true}) {
    updateSelected((c) => horizontal
        ? c.copyWith(flipH: !c.flipH)
        : c.copyWith(flipV: !c.flipV));
  }


  void duplicateSelected() {
    final clip = selected;
    if (clip == null) return;
    final copy = clip.copyWith(
      id: 'c${_idCounter++}',
      timelineStartMs: clip.timelineEndMs,
    );
    final trackId = clip.trackId ?? videoTrack.id;
    final tracks = [
      for (final t in _project.tracks)
        if (t.id == trackId)
          t.copyWith(clips: [...t.clips, copy])
        else
          t,
    ];
    _commit(_project.copyWith(tracks: tracks), select: copy.id);
  }

  void setAspect(AspectOption a) {
    _project = _project.copyWith(aspect: a, updatedAt: DateTime.now());
    notifyListeners();
    _scheduleAutosave();
  }

  void setExportSettings(ExportSettings s) {
    _project = _project.copyWith(exportSettings: s, updatedAt: DateTime.now());
    notifyListeners();
    _scheduleAutosave();
  }


  // ------------------------------------------------------ creative tools

  EditorTrack get textTrack =>
      _project.tracks.firstWhere((t) => t.type == TrackType.text,
          orElse: () => _project.tracks.first);

  EditorTrack get audioTrack =>
      _project.tracks.firstWhere((t) => t.type == TrackType.audio,
          orElse: () => _project.tracks.first);

  EditorTrack get overlayTrack =>
      _project.tracks.firstWhere((t) => t.type == TrackType.overlay,
          orElse: () => _project.tracks.first);

  void addTextClip({String text = 'Title', int durationMs = 3000}) {
    final start = positionMs;
    final id = 'txt${_idCounter++}';
    final clip = TimelineClip(
      id: id,
      path: '',
      trackId: textTrack.id,
      timelineStartMs: start,
      sourceDurationMs: durationMs,
      outMs: durationMs,
      isText: true,
      hasAudio: false,
      titleData: TitleData(text: text),
    );
    final tracks = [
      for (final t in _project.tracks)
        t.id == textTrack.id ? t.copyWith(clips: [...t.clips, clip]) : t,
    ];
    _commit(_project.copyWith(tracks: tracks), select: id);
    selectedTrackId = textTrack.id;
  }

  Future<int> addAudio(List<String> paths) async {
    isLoadingMedia = true;
    notifyListeners();
    var added = 0;
    final assets = [..._project.assets];
    final audioClips = [...audioTrack.clips];
    var cursor = audioClips.isEmpty
        ? 0
        : audioClips.map((c) => c.timelineEndMs).reduce((a, b) => a > b ? a : b);

    for (final path in paths) {
      final info = await MediaProbe.probe(path);
      // Audio files may report as no video — accept duration-only.
      final dur = info?.durationMs ?? 0;
      if (dur <= 0) continue;
      final assetId = 'a${_idCounter++}';
      assets.add(MediaAsset(
        id: assetId,
        uri: path,
        type: TrackType.audio,
        durationMs: dur,
        width: info?.width ?? 0,
        height: info?.height ?? 0,
        hasAudio: true,
      ));
      final clipId = 'c${_idCounter++}';
      audioClips.add(TimelineClip(
        id: clipId,
        path: path,
        assetId: assetId,
        trackId: audioTrack.id,
        timelineStartMs: cursor,
        sourceDurationMs: dur,
        hasAudio: true,
        isImage: false,
      ));
      cursor += dur;
      added++;
      selectedId = clipId;
      selectedTrackId = audioTrack.id;
    }
    isLoadingMedia = false;
    if (added > 0) {
      final tracks = [
        for (final t in _project.tracks)
          t.id == audioTrack.id ? t.copyWith(clips: audioClips) : t,
      ];
      _commit(_project.copyWith(assets: assets, tracks: tracks));
    } else {
      notifyListeners();
    }
    return added;
  }

  void setTransitionOut(TransitionType type, {int durationMs = 500}) {
    updateSelected((c) => c.copyWith(
          transitionOut: ClipTransition(type: type, durationMs: durationMs),
        ));
  }

  void setMask(ClipMask mask) => updateSelected((c) => c.copyWith(mask: mask));

  void setChromaKey(ChromaKey key) =>
      updateSelected((c) => c.copyWith(chromaKey: key));

  void setColorGrade(ColorGrade grade) =>
      updateSelected((c) => c.copyWith(colorGrade: grade));

  void setSpeedRamp(SpeedRamp ramp) =>
      updateSelected((c) => c.copyWith(speedRamp: ramp));

  void setTitleData(TitleData data) =>
      updateSelected((c) => c.copyWith(titleData: data));


  Future<void> _afterStructureChange() async {
    if (clips.isEmpty) {
      await pause();
      final old = _player;
      _player = null;
      _playerPath = null;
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
    _autosave?.cancel();
    _player?.dispose();
    super.dispose();
  }
}
