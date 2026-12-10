import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../effects/effect_registry.dart';
import '../models/clip.dart';
import '../models/project.dart';
import '../services/thumbnail_service.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';

/// Multi-track timeline with fixed centre playhead.
/// Tracks: Video, Effects, Audio (and more as added).
class TimelineView extends StatefulWidget {
  const TimelineView({super.key, required this.editor, required this.onAddMedia});

  final EditorController editor;
  final VoidCallback onAddMedia;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> {
  static const double _pxPerSecond = 64;
  static const double _clipHeight = 48;
  static const double _effectHeight = 28;
  static const double _audioHeight = 28;

  final ScrollController _scroll = ScrollController();
  final Map<String, Future<String?>> _thumbs = {};
  bool _userScrolling = false;

  // Effect block being dragged/resized (committed once, when the finger lifts).
  String? _dragId;
  int _dragStart = 0;
  int _dragEnd = 0;

  EditorController get ed => widget.editor;

  @override
  void initState() {
    super.initState();
    ed.addListener(_followPlayhead);
  }

  @override
  void dispose() {
    ed.removeListener(_followPlayhead);
    _scroll.dispose();
    super.dispose();
  }

  double _msToPx(int ms) => ms / 1000.0 * _pxPerSecond;

  void _followPlayhead() {
    if (_userScrolling || !_scroll.hasClients) return;
    final target = _msToPx(ed.positionMs).clamp(0.0, _scroll.position.maxScrollExtent);
    if (( _scroll.offset - target).abs() > 0.5) _scroll.jumpTo(target);
  }

  bool _onScroll(ScrollNotification n) {
    if (n is ScrollStartNotification && n.dragDetails != null) {
      _userScrolling = true;
      if (ed.isPlaying) ed.pause();
    } else if (n is ScrollUpdateNotification && _userScrolling) {
      final ms = (_scroll.offset / _pxPerSecond * 1000).round();
      ed.seek(ms);
    } else if (n is ScrollEndNotification) {
      _userScrolling = false;
    }
    return false;
  }

  Future<String?> _thumb(TimelineClip c) {
    if (c.isEffect || c.path.isEmpty) return Future.value(null);
    return _thumbs.putIfAbsent(
      '${c.path}@${c.inMs}',
      () => ThumbnailService.frameAt(c.path, timeMs: c.inMs, height: 96),
    );
  }

  Color _trackColor(TrackType type) => switch (type) {
        TrackType.video || TrackType.image => AppColors.panelHigh,
        TrackType.effect => AppColors.effectTrack,
        TrackType.audio => const Color(0xFF2A6B5A),
        TrackType.overlay => const Color(0xFF5A4A2A),
        TrackType.text => const Color(0xFF4A4A6A),
      };


  Widget _markerFlags(double totalPx) {
    return SizedBox(
      height: 14,
      width: totalPx,
      child: Stack(
        children: [
          for (final m in ed.markers)
            Positioned(
              left: _msToPx(m.timeMs) - 5,
              top: 0,
              child: GestureDetector(
                onTap: () => ed.seek(m.timeMs),
                onLongPress: () => ed.removeMarker(m.id),
                child: const Icon(Icons.flag, size: 12, color: AppColors.accent),
              ),
            ),
        ],
      ),
    );
  }

  double _trackHeight(TrackType type) => switch (type) {
        TrackType.video || TrackType.image => _clipHeight,
        TrackType.effect => _effectHeight,
        _ => _audioHeight,
      };

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final half = box.maxWidth / 2;
        return ListenableBuilder(
          listenable: ed,
          builder: (context, _) {
            final totalPx = _msToPx(ed.totalMs.clamp(1000, 1 << 30)) + 80;
            return Stack(
              children: [
                NotificationListener<ScrollNotification>(
                  onNotification: _onScroll,
                  child: SingleChildScrollView(
                    controller: _scroll,
                    scrollDirection: Axis.horizontal,
                    dragStartBehavior: DragStartBehavior.down,
                    child: Padding(
                      padding: EdgeInsets.symmetric(horizontal: half),
                      child: SizedBox(
                        width: totalPx,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _markerFlags(totalPx),
                            _buildTracks(),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: half - 1,
                  top: 0,
                  bottom: 0,
                  child: IgnorePointer(child: Container(width: 2, color: Colors.white)),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Widget _buildTracks() {
    final tracks = [...ed.tracks]..sort((a, b) => a.order.compareTo(b.order));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 4),
        for (final track in tracks) ...[
          _trackRow(track),
          const SizedBox(height: 4),
        ],
        // Add media on main track
        Padding(
          padding: const EdgeInsets.only(left: 0, top: 2),
          child: InkWell(
            onTap: widget.onAddMedia,
            child: Container(
              width: 40,
              height: 32,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(Icons.add, color: Colors.black, size: 20),
            ),
          ),
        ),
      ],
    );
  }

  /// Greedy lane assignment so overlapping effects sit on separate rows.
  Map<String, int> _effectLanes(List<TimelineClip> list) {
    final lanes = <String, int>{};
    final laneEnds = <int>[];
    final sorted = [...list]..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
    for (final c in sorted) {
      final s = c.id == _dragId ? _dragStart : c.timelineStartMs;
      final e = c.id == _dragId ? _dragEnd : c.timelineEndMs;
      var lane = laneEnds.indexWhere((end) => end <= s);
      if (lane < 0) {
        laneEnds.add(e);
        lane = laneEnds.length - 1;
      } else {
        laneEnds[lane] = e;
      }
      lanes[c.id] = lane;
    }
    return lanes;
  }

  Widget _trackRow(EditorTrack track) {
    final isFx = track.type == TrackType.effect;
    final lanes = isFx ? _effectLanes(track.clips) : const <String, int>{};
    final laneCount = lanes.isEmpty ? 1 : lanes.values.reduce((a, b) => a > b ? a : b) + 1;
    final h = isFx ? laneCount * (_effectHeight + 2) : _trackHeight(track.type);
    return SizedBox(
      height: h,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Track label strip
          Positioned(
            left: -56,
            top: 0,
            bottom: 0,
            child: SizedBox(
              width: 52,
              child: Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: () => ed.toggleTrackMuted(track.id),
                  onLongPress: () => ed.toggleTrackLocked(track.id),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        track.name,
                        style: TextStyle(
                          fontSize: 9,
                          color: track.muted
                              ? Colors.redAccent
                              : (isFx ? AppColors.effectTrack : AppColors.textDim),
                          decoration:
                              track.muted ? TextDecoration.lineThrough : null,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (track.muted || track.locked)
                        Text(
                          [
                            if (track.muted) 'M',
                            if (track.locked) 'L',
                          ].join(''),
                          style: const TextStyle(fontSize: 8, color: AppColors.textDim),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          for (final c in track.clips)
            if (c.isEffect)
              _effectBlock(c, track, (lanes[c.id] ?? 0) * (_effectHeight + 2))
            else
              _clipBlock(c, track, h),
        ],
      ),
    );
  }

  int get _mainEnd {
    final list = ed.clips;
    if (list.isEmpty) return 0;
    return list.map((c) => c.timelineEndMs).reduce((a, b) => a > b ? a : b);
  }

  int _pxToMs(double px) => (px / _pxPerSecond * 1000).round();

  /// Snap to playhead / other clip edges within 120ms.
  int _snapMs(int ms) {
    const tol = 120;
    final pts = <int>{0, ed.positionMs, ed.totalMs};
    for (final tr in ed.tracks) {
      for (final c in tr.clips) {
        if (c.id == _dragId) continue;
        pts.add(c.timelineStartMs);
        pts.add(c.timelineEndMs);
      }
    }
    var best = ms;
    var bestD = tol + 1;
    for (final p in pts) {
      final d = (ms - p).abs();
      if (d < bestD) {
        bestD = d;
        best = p;
      }
    }
    return bestD <= tol ? best : ms;
  }

  void _beginDrag(TimelineClip c) {
    _dragId = c.id;
    _dragStart = c.timelineStartMs;
    _dragEnd = c.timelineEndMs;
    ed.select(c.id, trackId: c.trackId);
  }

  void _endDrag() {
    final id = _dragId;
    if (id == null) return;
    final s = _dragStart;
    final e = _dragEnd;
    setState(() => _dragId = null);
    ed.setClipRange(id, startMs: s, endMs: e);
  }

  /// Effect block on the Effects layer: drag the body to move, drag either
  /// edge to resize.
  Widget _effectBlock(TimelineClip c, EditorTrack track, double top) {
    final selected = c.id == ed.selectedId;
    final dragging = c.id == _dragId;
    final start = dragging ? _dragStart : c.timelineStartMs;
    final end = dragging ? _dragEnd : c.timelineEndMs;
    final width = _msToPx(end - start).clamp(28.0, 100000.0).toDouble();
    final id = c.registryEffectId;
    final label = (id == null ? null : EffectRegistry.byId(id)?.label) ?? 'Effect';
    final mainEnd = _mainEnd;
    const minMs = 100;
    const handle = 14.0;

    return Positioned(
      left: _msToPx(start),
      top: top,
      child: SizedBox(
        width: width,
        height: _effectHeight,
        child: Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => ed.select(selected ? null : c.id, trackId: track.id),
                onHorizontalDragStart: (_) => setState(() => _beginDrag(c)),
                onHorizontalDragUpdate: (d) {
                  final len = _dragEnd - _dragStart;
                  var s = _dragStart + _pxToMs(d.delta.dx);
                  s = s.clamp(0, (mainEnd - len).clamp(0, 1 << 30)).toInt();
                  s = _snapMs(s);
                  if (s + len > mainEnd) s = (mainEnd - len).clamp(0, mainEnd);
                  setState(() {
                    _dragStart = s;
                    _dragEnd = s + len;
                  });
                },
                onHorizontalDragEnd: (_) => _endDrag(),
                onHorizontalDragCancel: _endDrag,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.effectTrack,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: selected || dragging ? Colors.white : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: handle - 2),
                  alignment: Alignment.centerLeft,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 10),
                  ),
                ),
              ),
            ),
            if (selected || dragging) ...[
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: handle,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => setState(() => _beginDrag(c)),
                  onHorizontalDragUpdate: (d) => setState(() {
                    final s = (_dragStart + _pxToMs(d.delta.dx))
                        .clamp(0, _dragEnd - minMs)
                        .toInt();
                    _dragStart = s;
                  }),
                  onHorizontalDragEnd: (_) => _endDrag(),
                  onHorizontalDragCancel: _endDrag,
                  child: const Align(
                    child: Icon(Icons.chevron_left, size: 14, color: Colors.white),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: handle,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => setState(() => _beginDrag(c)),
                  onHorizontalDragUpdate: (d) => setState(() {
                    final e = (_dragEnd + _pxToMs(d.delta.dx))
                        .clamp(_dragStart + minMs, mainEnd > _dragStart + minMs ? mainEnd : _dragStart + minMs)
                        .toInt();
                    _dragEnd = e;
                  }),
                  onHorizontalDragEnd: (_) => _endDrag(),
                  onHorizontalDragCancel: _endDrag,
                  child: const Align(
                    child: Icon(Icons.chevron_right, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _clipBlock(TimelineClip c, EditorTrack track, double height) {
    final selected = c.id == ed.selectedId;
    final dragging = c.id == _dragId;
    final start = dragging ? _dragStart : c.timelineStartMs;
    final end = dragging ? _dragEnd : c.timelineEndMs;
    final width = _msToPx(end - start).clamp(20.0, 100000.0).toDouble();
    final color = _trackColor(track.type);
    const minMs = 100;
    const handle = 14.0;
    final bgOn = c.chromaKey.enabled;

    return Positioned(
      left: _msToPx(start),
      top: 0,
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: GestureDetector(
                onTap: () => ed.select(selected ? null : c.id, trackId: track.id),
                onHorizontalDragStart: (_) => setState(() => _beginDrag(c)),
                onHorizontalDragUpdate: (d) {
                  final len = _dragEnd - _dragStart;
                  var s = _dragStart + _pxToMs(d.delta.dx);
                  s = _snapMs(s.clamp(0, 1 << 30).toInt());
                  setState(() {
                    _dragStart = s;
                    _dragEnd = s + len;
                  });
                },
                onHorizontalDragEnd: (_) => _endDrag(),
                onHorizontalDragCancel: _endDrag,
                child: Container(
                  margin: const EdgeInsets.only(right: 1),
                  clipBehavior: Clip.hardEdge,
                  decoration: BoxDecoration(
                    color: color,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(
                      color: selected || dragging ? Colors.white : Colors.transparent,
                      width: 1.5,
                    ),
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      FutureBuilder<String?>(
                        future: _thumb(c),
                        builder: (context, snap) {
                          final path = snap.data;
                          if (path == null) return const SizedBox.shrink();
                          return DecoratedBox(
                            decoration: BoxDecoration(
                              image: DecorationImage(
                                image: FileImage(File(path)),
                                repeat: ImageRepeat.repeatX,
                                fit: BoxFit.fitHeight,
                                alignment: Alignment.centerLeft,
                              ),
                            ),
                          );
                        },
                      ),
                      Positioned(
                        left: handle,
                        top: 1,
                        right: handle,
                        child: Text(
                          '${((end - start) / 1000).toStringAsFixed(1)}s'
                          '${c.speed != 1 ? ' ${c.speed.toStringAsFixed(1)}x' : ''}'
                          '${c.reversed ? ' ⟲' : ''}'
                          '${bgOn ? ' BG' : ''}'
                          '${c.keyframeTracks.isNotEmpty ? ' ◆' : ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 9,
                            shadows: [Shadow(blurRadius: 3, color: Colors.black)],
                          ),
                        ),
                      ),
                      // CapCut-style keyframe diamonds on the layer
                      for (final kt in c.keyframeTracks)
                        for (final k in kt.keyframes)
                          Positioned(
                            left: (_msToPx(k.timeMs) - 6).clamp(0.0, width - 12),
                            bottom: 1,
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                ed.select(c.id, trackId: track.id);
                                ed.seek(c.timelineStartMs + k.timeMs);
                              },
                              child: Container(
                                width: 12,
                                height: 12,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: AppColors.accent,
                                  shape: BoxShape.circle,
                                  border: Border.all(color: Colors.white, width: 1.5),
                                  boxShadow: const [
                                    BoxShadow(color: Colors.black54, blurRadius: 3),
                                  ],
                                ),
                                child: const Icon(Icons.diamond, size: 8, color: Colors.black),
                              ),
                            ),
                          ),
                    ],
                  ),
                ),
              ),
            ),
            // Left / right trim handles (all layers including video & effects siblings)
            if (selected || dragging) ...[
              Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: handle,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => setState(() => _beginDrag(c)),
                  onHorizontalDragUpdate: (d) => setState(() {
                    final s = (_dragStart + _pxToMs(d.delta.dx))
                        .clamp(0, _dragEnd - minMs)
                        .toInt();
                    _dragStart = s;
                  }),
                  onHorizontalDragEnd: (_) => _endDrag(),
                  onHorizontalDragCancel: _endDrag,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: const BorderRadius.horizontal(left: Radius.circular(5)),
                    ),
                    child: const Icon(Icons.chevron_left, size: 14, color: Colors.white),
                  ),
                ),
              ),
              Positioned(
                right: 0,
                top: 0,
                bottom: 0,
                width: handle,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onHorizontalDragStart: (_) => setState(() => _beginDrag(c)),
                  onHorizontalDragUpdate: (d) => setState(() {
                    final e = (_dragEnd + _pxToMs(d.delta.dx))
                        .clamp(_dragStart + minMs, 1 << 30)
                        .toInt();
                    _dragEnd = e;
                  }),
                  onHorizontalDragEnd: (_) => _endDrag(),
                  onHorizontalDragCancel: _endDrag,
                  child: Container(
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: const BorderRadius.horizontal(right: Radius.circular(5)),
                    ),
                    child: const Icon(Icons.chevron_right, size: 14, color: Colors.white),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

