import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../models/clip.dart';
import '../services/thumbnail_service.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';

/// Scrolling timeline with a fixed playhead in the middle (CapCut style):
/// dragging scrolls the timeline and seeks, playing scrolls it automatically.
class TimelineView extends StatefulWidget {
  const TimelineView({super.key, required this.editor, required this.onAddMedia});

  final EditorController editor;
  final VoidCallback onAddMedia;

  @override
  State<TimelineView> createState() => _TimelineViewState();
}

class _TimelineViewState extends State<TimelineView> {
  static const double _pxPerSecond = 64;
  static const double _clipHeight = 56;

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
    if ((_scroll.offset - target).abs() > 0.5) _scroll.jumpTo(target);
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

  Future<String?> _thumb(VideoClip c) {
    return _thumbs.putIfAbsent(
      '${c.path}@${c.inMs}',
      () => ThumbnailService.frameAt(c.path, timeMs: c.inMs, height: 112),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final half = box.maxWidth / 2;
        return ListenableBuilder(
          listenable: ed,
          builder: (context, _) {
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
                      child: _buildTracks(),
                    ),
                  ),
                ),
                // Fixed playhead.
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
    final clips = ed.clips;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 22), // ruler gap
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final c in clips) _clipBlock(c),
            const SizedBox(width: 6),
            InkWell(
              onTap: widget.onAddMedia,
              child: Container(
                width: 46,
                height: _clipHeight,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Icon(Icons.add, color: Colors.black),
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        // Separate Effects layer (purple track under the main video/photo track).
        Row(
          children: [
            for (final c in clips)
              SizedBox(
                width: _msToPx(c.timelineMs),
                height: 24,
                child: Container(
                  margin: const EdgeInsets.only(right: 2),
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  alignment: Alignment.centerLeft,
                  decoration: BoxDecoration(
                    color: c.effects.isEmpty
                        ? AppColors.panelHigh.withValues(alpha: 0.35)
                        : AppColors.effectTrack,
                    borderRadius: BorderRadius.circular(5),
                    border: c.effects.isEmpty
                        ? Border.all(color: AppColors.panelHigh, width: 1)
                        : null,
                  ),
                  child: Text(
                    c.effects.isEmpty
                        ? 'Effects'
                        : c.effects.map((e) => e.label).join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10,
                      color: c.effects.isEmpty ? AppColors.textDim : Colors.white,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _clipBlock(VideoClip c) {
    final selected = c.id == ed.selectedId;
    final width = _msToPx(c.timelineMs).clamp(24.0, 100000.0).toDouble();
    return GestureDetector(
      onTap: () => ed.select(selected ? null : c.id),
      child: Container(
        width: width,
        height: _clipHeight,
        margin: const EdgeInsets.only(right: 2),
        clipBehavior: Clip.hardEdge,
        decoration: BoxDecoration(
          color: AppColors.panelHigh,
          borderRadius: BorderRadius.circular(5),
          border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 2),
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
              left: 4,
              top: 2,
              child: Text(
                '${(c.timelineMs / 1000).toStringAsFixed(1)}s'
                '${c.speed != 1 ? '  ${c.speed.toStringAsFixed(1)}x' : ''}'
                '${c.reversed ? '  ⟲' : ''}',
                style: const TextStyle(
                  fontSize: 10,
                  shadows: [Shadow(blurRadius: 3, color: Colors.black)],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
