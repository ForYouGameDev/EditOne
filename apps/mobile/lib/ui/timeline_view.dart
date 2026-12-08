import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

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

  Widget _trackRow(EditorTrack track) {
    final h = _trackHeight(track.type);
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
                    color: track.type == TrackType.effect
                        ? AppColors.effectTrack
                        : AppColors.textDim,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ),
          for (final c in track.clips) _clipBlock(c, track, h),
        ],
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
