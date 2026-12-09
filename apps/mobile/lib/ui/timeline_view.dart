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
                        child: _buildTracks(),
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
            left: -52,
            top: 0,
            bottom: 0,
            child: SizedBox(
              width: 48,
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  track.name,
                  style: TextStyle(
                    fontSize: 9,
                    color: isFx ? AppColors.effectTrack : AppColors.textDim,
                  ),
                  overflow: TextOverflow.ellipsis,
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
    ed.setEffectRange(id, startMs: s, endMs: e);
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
    final left = _msToPx(c.timelineStartMs);
    final width = _msToPx(c.timelineMs).clamp(16.0, 100000.0).toDouble();
    final color = _trackColor(track.type);

    return Positioned(
      left: left,
      top: 0,
      child: GestureDetector(
        onTap: () => ed.select(selected ? null : c.id, trackId: track.id),
        child: Container(
          width: width,
          height: height,
          margin: const EdgeInsets.only(right: 1),
          clipBehavior: Clip.hardEdge,
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(5),
            border: Border.all(
              color: selected ? Colors.white : Colors.transparent,
              width: 1.5,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (!c.isEffect)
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
                left: 3,
                top: 1,
                right: 3,
                child: Text(
                  c.isEffect
                      ? c.effects.map((e) => e.label).join(' · ')
                      : '${(c.timelineMs / 1000).toStringAsFixed(1)}s'
                          '${c.speed != 1 ? ' ${c.speed.toStringAsFixed(1)}x' : ''}'
                          '${c.reversed ? ' ⟲' : ''}'
                          '${c.keyframeTracks.isNotEmpty ? ' ◆' : ''}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: c.isEffect ? 10 : 9,
                    shadows: const [Shadow(blurRadius: 3, color: Colors.black)],
                  ),
                ),
              ),
              // Keyframe diamonds
              if (!c.isEffect)
                for (final kt in c.keyframeTracks)
                  for (final k in kt.keyframes)
                    Positioned(
                      left: (_msToPx(k.timeMs) - 3).clamp(0.0, width - 6),
                      bottom: 2,
                      child: const Icon(Icons.diamond, size: 8, color: AppColors.accent),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
