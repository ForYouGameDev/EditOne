import 'package:flutter/material.dart';

import '../models/clip.dart';
import '../models/keyframe.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';

/// CapCut-style keyframe panel: easy add, interactive graph, preset + custom curves.
class KeyframeEditor extends StatelessWidget {
  const KeyframeEditor({super.key, required this.editor});

  final EditorController editor;

  static Future<void> open(BuildContext context, EditorController ed) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.panel,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        minChildSize: 0.45,
        maxChildSize: 0.95,
        builder: (context, scroll) => KeyframeEditor(editor: ed),
      ),
    );
  }

  void _toast(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        duration: const Duration(seconds: 2),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: editor,
      builder: (context, _) {
        final clip = editor.selected;
        if (clip == null) {
          return const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'Select a clip on the timeline to add keyframes',
              style: TextStyle(color: AppColors.textDim),
            ),
          );
        }
        final prop = editor.activeKeyProp ?? KeyProp.opacity;
        final track = clip.trackFor(prop);
        final keys = [...(track?.keyframes ?? const <Keyframe>[])]
          ..sort((a, b) => a.timeMs.compareTo(b.timeMs));
        final localMs =
            (editor.positionMs - clip.timelineStartMs).clamp(0, clip.timelineMs);
        final currentVal = clip.valueAt(prop, localMs);

        Keyframe? atPlayhead;
        for (final k in keys) {
          if ((k.timeMs - localMs).abs() < 50) {
            atPlayhead = k;
            break;
          }
        }

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Text(
                    'Keyframes',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const Spacer(),
                  Text(
                    '${(localMs / 1000).toStringAsFixed(2)}s',
                    style: const TextStyle(
                        fontSize: 12, color: AppColors.textDim),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              const Text(
                'Tap graph to add · Drag points · Pick a curve below',
                style: TextStyle(fontSize: 11, color: AppColors.textDim),
              ),
              const SizedBox(height: 10),

              SizedBox(
                height: 34,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final p in KeyProp.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(p.label,
                                  style: const TextStyle(fontSize: 12)),
                              if ((clip.trackFor(p)?.keyframes.length ?? 0) >
                                  0) ...[
                                const SizedBox(width: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 5, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: prop == p
                                        ? Colors.black26
                                        : AppColors.accent
                                            .withValues(alpha: 0.25),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    '${clip.trackFor(p)!.keyframes.length}',
                                    style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          selected: prop == p,
                          onSelected: (_) => editor.setActiveKeyProp(p),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),

              SizedBox(
                height: 150,
                child: _InteractiveGraph(
                  clipDurationMs: clip.timelineMs,
                  min: prop.min,
                  max: prop.max,
                  keyframes: keys,
                  playheadLocalMs: localMs,
                  currentValue: currentVal,
                  onMove: (id, time, value) =>
                      editor.updateKeyframe(prop, id, timeMs: time, value: value),
                  onSelect: (id) {
                    final k = keys.where((e) => e.id == id).firstOrNull;
                    if (k != null) {
                      editor.seek(clip.timelineStartMs + k.timeMs);
                    }
                  },
                  onAddAt: (timeMs, value) {
                    editor.seek(clip.timelineStartMs + timeMs);
                    editor.addKeyframeAtPlayhead(prop, value: value);
                    _toast(context,
                        'Keyframe added · ${prop.label} @ ${(timeMs / 1000).toStringAsFixed(2)}s');
                  },
                ),
              ),
              const SizedBox(height: 8),

              Row(
                children: [
                  Expanded(
                    child: Slider(
                      value: currentVal.clamp(prop.min, prop.max),
                      min: prop.min,
                      max: prop.max,
                      onChanged: (v) {
                        editor.updateSelected((c) {
                          return switch (prop) {
                            KeyProp.opacity => c.copyWith(opacity: v),
                            KeyProp.scale => c.copyWith(scale: v),
                            KeyProp.positionX => c.copyWith(positionX: v),
                            KeyProp.positionY => c.copyWith(positionY: v),
                            KeyProp.rotation => c.copyWith(rotation: v),
                            KeyProp.volume => c.copyWith(volume: v),
                            KeyProp.brightness => c.copyWith(brightness: v),
                            KeyProp.contrast => c.copyWith(contrast: v),
                            KeyProp.saturation => c.copyWith(saturation: v),
                          };
                        });
                      },
                      onChangeEnd: (v) {
                        final hasKeys =
                            (clip.trackFor(prop)?.keyframes.isNotEmpty ?? false);
                        if (hasKeys) {
                          editor.addKeyframeAtPlayhead(prop, value: v);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    currentVal.toStringAsFixed(2),
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 10),
                    ),
                    onPressed: () {
                      editor.addKeyframeAtPlayhead(prop);
                      _toast(context, 'Keyframe on layer · ${prop.label}');
                    },
                    icon: const Icon(Icons.diamond, size: 16),
                    label: const Text('Add',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
              const SizedBox(height: 8),

              const Text(
                'Curve / graph',
                style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final mode in Interpolation.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          label: Text(mode.shortLabel,
                              style: const TextStyle(fontSize: 11)),
                          selected: atPlayhead?.interpolation == mode ||
                              (atPlayhead == null &&
                                  mode == Interpolation.linear),
                          onSelected: (_) {
                            final current = atPlayhead;
                            if (current != null) {
                              _setInterp(clip, prop, keys, current, mode);
                            } else {
                              editor.addKeyframeAtPlayhead(prop);
                              final updated = editor.selected;
                              if (updated != null) {
                                final t = updated.trackFor(prop);
                                if (t != null && t.keyframes.isNotEmpty) {
                                  final sorted = [...t.keyframes]
                                    ..sort((a, b) =>
                                        a.timeMs.compareTo(b.timeMs));
                                  Keyframe? near;
                                  for (final k in sorted) {
                                    if ((k.timeMs - localMs).abs() < 50) {
                                      near = k;
                                      break;
                                    }
                                  }
                                  if (near != null) {
                                    _setInterp(
                                        updated, prop, sorted, near, mode);
                                  }
                                }
                              }
                            }
                          },
                        ),
                      ),
                  ],
                ),
              ),

              if (atPlayhead != null &&
                  atPlayhead.interpolation == Interpolation.custom) ...[
                Builder(builder: (context) {
                  final kf = atPlayhead!;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 8),
                      const Text(
                        'Custom graph — drag the two handles',
                        style: TextStyle(
                            fontSize: 12, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 100,
                        child: _BezierEditor(
                          x1: kf.bx1,
                          y1: kf.by1,
                          x2: kf.bx2,
                          y2: kf.by2,
                          onChanged: (x1, y1, x2, y2) {
                            final list = <Keyframe>[
                              for (final x in keys)
                                x.id == kf.id
                                    ? x.copyWith(
                                        bx1: x1, by1: y1, bx2: x2, by2: y2)
                                    : x,
                            ];
                            final tracks = <KeyframeTrack>[
                              for (final t in clip.keyframeTracks)
                                if (t.property != prop) t,
                              KeyframeTrack(
                                  property: prop, keyframes: list),
                            ];
                            editor.updateSelected(
                                (c) => c.copyWith(keyframeTracks: tracks));
                          },
                        ),
                      ),
                    ],
                  );
                }),
              ],

              const SizedBox(height: 6),

              Expanded(
                child: keys.isEmpty
                    ? const Center(
                        child: Text(
                          'No keyframes.\nTap the graph or press Add.',
                          textAlign: TextAlign.center,
                          style:
                              TextStyle(color: AppColors.textDim, fontSize: 13),
                        ),
                      )
                    : ListView.builder(
                        itemCount: keys.length,
                        itemBuilder: (_, i) {
                          final k = keys[i];
                          final isNear = (k.timeMs - localMs).abs() < 50;
                          return ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.diamond,
                              size: 18,
                              color: isNear
                                  ? AppColors.accent
                                  : AppColors.textDim,
                            ),
                            title: Text(
                              '${(k.timeMs / 1000).toStringAsFixed(2)}s  →  ${k.value.toStringAsFixed(2)}',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: isNear
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                              ),
                            ),
                            subtitle: Text(
                              k.interpolation.label,
                              style: const TextStyle(
                                  fontSize: 11, color: AppColors.textDim),
                            ),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () =>
                                  editor.removeKeyframe(prop, k.id),
                            ),
                            onTap: () {
                              editor.seek(clip.timelineStartMs + k.timeMs);
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _setInterp(
    TimelineClip clip,
    KeyProp prop,
    List<Keyframe> keys,
    Keyframe k,
    Interpolation mode,
  ) {
    final list = <Keyframe>[
      for (final x in keys)
        x.id == k.id ? x.copyWith(interpolation: mode) : x,
    ];
    final tracks = <KeyframeTrack>[
      for (final t in clip.keyframeTracks)
        if (t.property != prop) t,
      KeyframeTrack(property: prop, keyframes: list),
    ];
    editor.updateSelected((c) => c.copyWith(keyframeTracks: tracks));
  }
}

class _InteractiveGraph extends StatefulWidget {
  const _InteractiveGraph({
    required this.clipDurationMs,
    required this.min,
    required this.max,
    required this.keyframes,
    required this.playheadLocalMs,
    required this.currentValue,
    required this.onMove,
    required this.onSelect,
    required this.onAddAt,
  });

  final int clipDurationMs;
  final double min;
  final double max;
  final List<Keyframe> keyframes;
  final int playheadLocalMs;
  final double currentValue;
  final void Function(String id, int timeMs, double value) onMove;
  final void Function(String id) onSelect;
  final void Function(int timeMs, double value) onAddAt;

  @override
  State<_InteractiveGraph> createState() => _InteractiveGraphState();
}

class _InteractiveGraphState extends State<_InteractiveGraph> {
  String? _dragId;
  Size? _size;
  bool _didDrag = false;

  double _xOf(int ms) {
    final d = widget.clipDurationMs.clamp(1, 1 << 30);
    return (ms / d) * (_size?.width ?? 1);
  }

  double _yOf(double v) {
    final range =
        (widget.max - widget.min).abs() < 0.0001 ? 1.0 : (widget.max - widget.min);
    final h = _size?.height ?? 1;
    return h - ((v - widget.min) / range) * h;
  }

  int _msOf(double x) {
    final d = widget.clipDurationMs.clamp(1, 1 << 30);
    final w = _size?.width ?? 1;
    return ((x / w) * d).round().clamp(0, d);
  }

  double _valOf(double y) {
    final range =
        (widget.max - widget.min).abs() < 0.0001 ? 1.0 : (widget.max - widget.min);
    final h = _size?.height ?? 1;
    final t = 1.0 - (y / h);
    return (widget.min + t * range).clamp(widget.min, widget.max);
  }

  String? _hitTest(Offset local) {
    for (final k in widget.keyframes) {
      final p = Offset(_xOf(k.timeMs), _yOf(k.value));
      if ((p - local).distance < 20) return k.id;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        _size = Size(constraints.maxWidth, constraints.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTapUp: (d) {
            if (_didDrag) return;
            final id = _hitTest(d.localPosition);
            if (id != null) {
              widget.onSelect(id);
            } else {
              final time = _msOf(d.localPosition.dx);
              final value = _valOf(d.localPosition.dy);
              widget.onAddAt(time, value);
            }
          },
          onPanStart: (d) {
            _didDrag = false;
            final id = _hitTest(d.localPosition);
            if (id != null) {
              setState(() => _dragId = id);
              widget.onSelect(id);
            }
          },
          onPanUpdate: (d) {
            if (_dragId == null) return;
            _didDrag = true;
            final time = _msOf(d.localPosition.dx);
            final value = _valOf(d.localPosition.dy);
            widget.onMove(_dragId!, time, value);
          },
          onPanEnd: (_) {
            setState(() => _dragId = null);
            Future.microtask(() => _didDrag = false);
          },
          onPanCancel: () {
            setState(() => _dragId = null);
            _didDrag = false;
          },
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: AppColors.panelHigh),
            ),
            child: CustomPaint(
              painter: _GraphPainter(
                durationMs: widget.clipDurationMs.clamp(1, 1 << 30),
                min: widget.min,
                max: widget.max,
                keyframes: widget.keyframes,
                playheadMs: widget.playheadLocalMs,
                currentValue: widget.currentValue,
                dragId: _dragId,
              ),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

class _GraphPainter extends CustomPainter {
  _GraphPainter({
    required this.durationMs,
    required this.min,
    required this.max,
    required this.keyframes,
    required this.playheadMs,
    required this.currentValue,
    this.dragId,
  });

  final int durationMs;
  final double min;
  final double max;
  final List<Keyframe> keyframes;
  final int playheadMs;
  final double currentValue;
  final String? dragId;

  @override
  void paint(Canvas canvas, Size size) {
    final range = (max - min).abs() < 0.0001 ? 1.0 : (max - min);
    double xOf(int ms) => (ms / durationMs) * size.width;
    double yOf(double v) => size.height - ((v - min) / range) * size.height;

    final grid = Paint()
      ..color = AppColors.panelHigh.withValues(alpha: 0.7)
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
      final x = size.width * i / 4;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }

    final sorted = [...keyframes]..sort((a, b) => a.timeMs.compareTo(b.timeMs));

    if (sorted.isNotEmpty) {
      final path = Path();
      path.moveTo(0, yOf(sorted.first.value));
      path.lineTo(xOf(sorted.first.timeMs), yOf(sorted.first.value));

      for (var i = 0; i < sorted.length - 1; i++) {
        final a = sorted[i];
        final b = sorted[i + 1];
        final span = (b.timeMs - a.timeMs).clamp(1, 1 << 30);
        const steps = 24;
        for (var s = 1; s <= steps; s++) {
          final t = s / steps;
          final localT = a.timeMs + (span * t).round();
          final eased = KeyframeTrack.easeFor(t, a);
          final v = a.value + (b.value - a.value) * eased;
          path.lineTo(xOf(localT), yOf(v));
        }
      }
      path.lineTo(size.width, yOf(sorted.last.value));

      final fill = Path.from(path)
        ..lineTo(size.width, size.height)
        ..lineTo(0, size.height)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..color = AppColors.accent.withValues(alpha: 0.12)
          ..style = PaintingStyle.fill,
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round,
      );
    }

    final phX = xOf(playheadMs).clamp(0.0, size.width);
    canvas.drawLine(
      Offset(phX, 0),
      Offset(phX, size.height),
      Paint()
        ..color = Colors.white.withValues(alpha: 0.55)
        ..strokeWidth = 1.5,
    );
    canvas.drawCircle(Offset(phX, yOf(currentValue)), 5, Paint()..color = Colors.white);
    canvas.drawCircle(
      Offset(phX, yOf(currentValue)),
      5,
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    for (final k in sorted) {
      final center = Offset(xOf(k.timeMs), yOf(k.value));
      final isDrag = k.id == dragId;
      final r = isDrag ? 8.0 : 6.5;
      canvas.drawCircle(
        center,
        r + 3,
        Paint()..color = AppColors.accent.withValues(alpha: isDrag ? 0.35 : 0.2),
      );
      canvas.drawCircle(center, r, Paint()..color = AppColors.accent);
      canvas.drawCircle(
        center,
        r,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) =>
      old.durationMs != durationMs ||
      old.keyframes != keyframes ||
      old.playheadMs != playheadMs ||
      old.currentValue != currentValue ||
      old.dragId != dragId;
}

class _BezierEditor extends StatefulWidget {
  const _BezierEditor({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
    required this.onChanged,
  });

  final double x1, y1, x2, y2;
  final void Function(double x1, double y1, double x2, double y2) onChanged;

  @override
  State<_BezierEditor> createState() => _BezierEditorState();
}

class _BezierEditorState extends State<_BezierEditor> {
  late double x1, y1, x2, y2;
  int? _drag;

  @override
  void initState() {
    super.initState();
    x1 = widget.x1;
    y1 = widget.y1;
    x2 = widget.x2;
    y2 = widget.y2;
  }

  @override
  void didUpdateWidget(covariant _BezierEditor old) {
    super.didUpdateWidget(old);
    if (_drag == null) {
      x1 = widget.x1;
      y1 = widget.y1;
      x2 = widget.x2;
      y2 = widget.y2;
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final size = Size(c.maxWidth, c.maxHeight);
        Offset p1() => Offset(x1 * size.width, (1 - y1) * size.height);
        Offset p2() => Offset(x2 * size.width, (1 - y2) * size.height);

        return GestureDetector(
          onPanStart: (d) {
            final a = (d.localPosition - p1()).distance;
            final b = (d.localPosition - p2()).distance;
            _drag = a <= b ? 1 : 2;
          },
          onPanUpdate: (d) {
            final nx = (d.localPosition.dx / size.width).clamp(0.0, 1.0);
            final ny = (1 - d.localPosition.dy / size.height).clamp(-0.5, 1.5);
            setState(() {
              if (_drag == 1) {
                x1 = nx;
                y1 = ny;
              } else {
                x2 = nx;
                y2 = ny;
              }
            });
            widget.onChanged(x1, y1, x2, y2);
          },
          onPanEnd: (_) => _drag = null,
          child: Container(
            decoration: BoxDecoration(
              color: AppColors.background,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: AppColors.panelHigh),
            ),
            child: CustomPaint(
              painter: _BezierPainter(x1: x1, y1: y1, x2: x2, y2: y2),
              child: const SizedBox.expand(),
            ),
          ),
        );
      },
    );
  }
}

class _BezierPainter extends CustomPainter {
  _BezierPainter({
    required this.x1,
    required this.y1,
    required this.x2,
    required this.y2,
  });

  final double x1, y1, x2, y2;

  @override
  void paint(Canvas canvas, Size size) {
    final start = Offset(0, size.height);
    final end = Offset(size.width, 0);
    final c1 = Offset(x1 * size.width, (1 - y1) * size.height);
    final c2 = Offset(x2 * size.width, (1 - y2) * size.height);

    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, end.dx, end.dy);
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5,
    );

    final handlePaint = Paint()
      ..color = Colors.white54
      ..strokeWidth = 1;
    canvas.drawLine(start, c1, handlePaint);
    canvas.drawLine(end, c2, handlePaint);

    void dot(Offset o, Color col) {
      canvas.drawCircle(o, 7, Paint()..color = col);
      canvas.drawCircle(
        o,
        7,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    dot(c1, AppColors.accent);
    dot(c2, const Color(0xFFFFB74D));
    canvas.drawCircle(start, 4, Paint()..color = Colors.white70);
    canvas.drawCircle(end, 4, Paint()..color = Colors.white70);
  }

  @override
  bool shouldRepaint(covariant _BezierPainter old) =>
      old.x1 != x1 || old.y1 != y1 || old.x2 != x2 || old.y2 != y2;
}
