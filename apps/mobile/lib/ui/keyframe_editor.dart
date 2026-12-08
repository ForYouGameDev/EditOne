import 'package:flutter/material.dart';

import '../models/keyframe.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';

/// Bottom sheet / panel: pick a property, show a simple value graph, add/edit keyframes.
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
        initialChildSize: 0.55,
        minChildSize: 0.35,
        maxChildSize: 0.85,
        builder: (context, scroll) => KeyframeEditor(editor: ed),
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
            child: Text('Select a clip to edit keyframes',
                style: TextStyle(color: AppColors.textDim)),
          );
        }
        final prop = editor.activeKeyProp ?? KeyProp.opacity;
        final track = clip.trackFor(prop);
        final keys = track?.keyframes ?? const [];

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Keyframes', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              Text(
                'Playhead: ${(editor.positionMs / 1000).toStringAsFixed(2)}s  ·  '
                'Clip local: ${((editor.positionMs - clip.timelineStartMs).clamp(0, clip.timelineMs) / 1000).toStringAsFixed(2)}s',
                style: const TextStyle(fontSize: 11, color: AppColors.textDim),
              ),
              const SizedBox(height: 10),
              // Property chips
              SizedBox(
                height: 36,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final p in KeyProp.values)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: ChoiceChip(
                          label: Text(p.label, style: const TextStyle(fontSize: 12)),
                          selected: prop == p,
                          onSelected: (_) => editor.setActiveKeyProp(p),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              // Graph
              SizedBox(
                height: 120,
                child: _KeyframeGraph(
                  clipDurationMs: clip.timelineMs,
                  min: prop.min,
                  max: prop.max,
                  keyframes: keys,
                  playheadLocalMs: (editor.positionMs - clip.timelineStartMs)
                      .clamp(0, clip.timelineMs),
                  currentValue: clip.valueAt(
                    prop,
                    (editor.positionMs - clip.timelineStartMs).clamp(0, clip.timelineMs),
                  ),
                  onMove: (id, time, value) =>
                      editor.updateKeyframe(prop, id, timeMs: time, value: value),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.accent,
                      foregroundColor: Colors.black,
                    ),
                    onPressed: () => editor.addKeyframeAtPlayhead(prop),
                    icon: const Icon(Icons.diamond, size: 16),
                    label: const Text('Add at playhead'),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    'Value: ${clip.valueAt(prop, (editor.positionMs - clip.timelineStartMs).clamp(0, clip.timelineMs)).toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 12, color: AppColors.textDim),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Keyframe list
              Expanded(
                child: keys.isEmpty
                    ? const Center(
                        child: Text('No keyframes — add one at the playhead',
                            style: TextStyle(color: AppColors.textDim, fontSize: 12)),
                      )
                    : ListView.builder(
                        itemCount: keys.length,
                        itemBuilder: (_, i) {
                          final k = keys[i];
                          return ListTile(
                            dense: true,
                            leading: const Icon(Icons.diamond, size: 16, color: AppColors.accent),
                            title: Text(
                              '${(k.timeMs / 1000).toStringAsFixed(2)}s  →  ${k.value.toStringAsFixed(2)}',
                              style: const TextStyle(fontSize: 13),
                            ),
                            subtitle: Text(k.interpolation.label,
                                style: const TextStyle(fontSize: 11)),
                            trailing: IconButton(
                              icon: const Icon(Icons.delete_outline, size: 18),
                              onPressed: () => editor.removeKeyframe(prop, k.id),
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
}

class _KeyframeGraph extends StatelessWidget {
  const _KeyframeGraph({
    required this.clipDurationMs,
    required this.min,
    required this.max,
    required this.keyframes,
    required this.playheadLocalMs,
    required this.currentValue,
    required this.onMove,
  });

  final int clipDurationMs;
  final double min;
  final double max;
  final List<Keyframe> keyframes;
  final int playheadLocalMs;
  final double currentValue;
  final void Function(String id, int timeMs, double value) onMove;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppColors.panelHigh),
      ),
      child: CustomPaint(
        painter: _GraphPainter(
          durationMs: clipDurationMs.clamp(1, 1 << 30),
          min: min,
          max: max,
          keyframes: keyframes,
          playheadMs: playheadLocalMs,
          currentValue: currentValue,
        ),
        child: const SizedBox.expand(),
      ),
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
  });

  final int durationMs;
  final double min;
  final double max;
  final List<Keyframe> keyframes;
  final int playheadMs;
  final double currentValue;

  @override
  void paint(Canvas canvas, Size size) {
    final range = (max - min).abs() < 0.0001 ? 1.0 : (max - min);
    double xOf(int ms) => (ms / durationMs) * size.width;
    double yOf(double v) => size.height - ((v - min) / range) * size.height;

    // Grid
    final grid = Paint()
      ..color = AppColors.panelHigh
      ..strokeWidth = 1;
    for (var i = 1; i < 4; i++) {
      final y = size.height * i / 4;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }

    // Curve through keyframes
    if (keyframes.length >= 2) {
      final sorted = [...keyframes]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
      final path = Path()..moveTo(xOf(sorted.first.timeMs), yOf(sorted.first.value));
      for (var i = 1; i < sorted.length; i++) {
        path.lineTo(xOf(sorted[i].timeMs), yOf(sorted[i].value));
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = AppColors.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2,
      );
    }

    // Keyframe points
    final dot = Paint()..color = AppColors.accent;
    for (final k in keyframes) {
      canvas.drawCircle(Offset(xOf(k.timeMs), yOf(k.value)), 5, dot);
      canvas.drawCircle(
        Offset(xOf(k.timeMs), yOf(k.value)),
        5,
        Paint()
          ..color = Colors.white
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5,
      );
    }

    // Playhead
    final phX = xOf(playheadMs).clamp(0.0, size.width);
    canvas.drawLine(
      Offset(phX, 0),
      Offset(phX, size.height),
      Paint()
        ..color = Colors.white70
        ..strokeWidth = 1,
    );
    // Current value marker
    canvas.drawCircle(
      Offset(phX, yOf(currentValue)),
      4,
      Paint()..color = Colors.white,
    );
  }

  @override
  bool shouldRepaint(covariant _GraphPainter old) =>
      old.durationMs != durationMs ||
      old.keyframes != keyframes ||
      old.playheadMs != playheadMs ||
      old.currentValue != currentValue;
}
