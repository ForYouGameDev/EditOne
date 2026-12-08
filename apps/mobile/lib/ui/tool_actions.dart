import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/aspect.dart';
import '../models/clip.dart';
import '../services/export_service.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';
import 'keyframe_editor.dart';
import 'tools.dart';

/// Runs a toolbar tool against the editor. Tools that are not built yet show a
/// "coming soon" message instead of silently doing nothing.
class ToolActions {
  const ToolActions._();

  static void run(BuildContext context, EditorController ed, Tool tool) {
    if (!tool.ready) {
      _toast(context, '${tool.label} is coming soon');
      return;
    }
    // Everything except aspect ratio works on the selected clip.
    final needsClip = tool.id != 'aspect' && tool.id != 'split';
    if (needsClip && ed.selected == null) {
      _toast(context, 'Select a clip on the timeline first');
      return;
    }

    switch (tool.id) {
      case 'split':
        if (!ed.split()) _toast(context, 'Move the playhead inside a clip to split');
      case 'delete':
        ed.deleteSelected();
      case 'duplicate':
        ed.duplicateSelected();
      case 'reverse':
        ed.updateSelected((c) => c.copyWith(reversed: !c.reversed));
        _toast(context, 'Reverse is applied on export (preview plays forward)');
      case 'volume':
        _slider(
          context,
          title: 'Volume',
          initial: ed.selected!.volume,
          min: 0,
          max: 2,
          format: (v) => '${(v * 100).round()}%',
          onDone: (v) => ed.updateSelected((c) => c.copyWith(volume: v)),
        );
      case 'speed':
        _slider(
          context,
          title: 'Speed',
          initial: ed.selected!.speed,
          min: 0.25,
          max: 8,
          format: (v) => '${v.toStringAsFixed(2)}x',
          onDone: (v) => ed.updateSelected((c) => c.copyWith(speed: v)),
        );
      case 'opacity':
        _slider(
          context,
          title: 'Opacity',
          initial: ed.selected!.opacity,
          min: 0,
          max: 1,
          format: (v) => '${(v * 100).round()}%',
          onDone: (v) => ed.updateSelected((c) => c.copyWith(opacity: v)),
        );
      case 'adjust' || 'adjust_root':
        _adjust(context, ed);
      case 'filters' || 'filters_root':
        _filters(context, ed);
      case 'clip_effects' || 'video_effects':
        _effects(context, ed);
      case 'keyframes':
        KeyframeEditor.open(context, ed);
      case 'aspect':
        _aspect(context, ed);
      case 'extract_audio':
        _extractAudio(context, ed);
    }
  }

  static void _toast(BuildContext context, String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 2)));
  }

  static Future<void> _sheet(BuildContext context, Widget child) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.panel,
      showDragHandle: true,
      builder: (_) => SafeArea(child: Padding(padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), child: child)),
    );
  }

  // ---------------------------------------------------------------- sheets

  static void _slider(
    BuildContext context, {
    required String title,
    required double initial,
    required double min,
    required double max,
    required String Function(double) format,
    required void Function(double) onDone,
  }) {
    var value = initial.clamp(min, max).toDouble();
    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('$title  ${format(value)}', style: const TextStyle(fontSize: 16)),
            Slider(
              value: value,
              min: min,
              max: max,
              onChanged: (v) => setState(() => value = v),
              onChangeEnd: onDone,
            ),
          ],
        ),
      ),
    );
  }

  static void _adjust(BuildContext context, EditorController ed) {
    var b = ed.selected!.brightness;
    var c = ed.selected!.contrast;
    var s = ed.selected!.saturation;
    Widget row(String label, double v, double min, double max, void Function(double) set,
        void Function(double) done, StateSetter setState) {
      return Row(children: [
        SizedBox(width: 90, child: Text(label)),
        Expanded(
          child: Slider(
            value: v,
            min: min,
            max: max,
            onChanged: (x) => setState(() => set(x)),
            onChangeEnd: done,
          ),
        ),
      ]);
    }

    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            row('Brightness', b, -0.5, 0.5, (x) => b = x,
                (x) => ed.updateSelected((k) => k.copyWith(brightness: x)), setState),
            row('Contrast', c, 0.5, 1.5, (x) => c = x,
                (x) => ed.updateSelected((k) => k.copyWith(contrast: x)), setState),
            row('Saturation', s, 0, 2, (x) => s = x,
                (x) => ed.updateSelected((k) => k.copyWith(saturation: x)), setState),
            TextButton(
              onPressed: () {
                ed.updateSelected((k) => k.copyWith(brightness: 0, contrast: 1, saturation: 1));
                Navigator.pop(context);
              },
              child: const Text('Reset'),
            ),
          ],
        ),
      ),
    );
  }

  static void _filters(BuildContext context, EditorController ed) {
    _sheet(
      context,
      ListenableBuilder(
        listenable: ed,
        builder: (context, _) {
          final current = ed.selected?.filter ?? ClipFilter.none;
          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              for (final f in ClipFilter.values)
                ChoiceChip(
                  label: Text(f.label),
                  selected: current == f,
                  onSelected: (_) => ed.updateSelected((c) => c.copyWith(filter: f)),
                ),
            ],
          );
        },
      ),
    );
  }

  static void _effects(BuildContext context, EditorController ed) {
    _sheet(
      context,
      ListenableBuilder(
        listenable: ed,
        builder: (context, _) {
          final active = ed.selected?.effects ?? const <ClipEffect>[];
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Effects', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 4),
              const Text(
                'Tap an effect to place it on the Effects track (same span as the selected clip).',
                style: TextStyle(color: AppColors.textDim, fontSize: 12),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final e in ClipEffect.values)
                    FilterChip(
                      label: Text(e.label),
                      selected: active.contains(e),
                      onSelected: (on) {
                        ed.addEffectClip(e);
                        if (on && ed.selected != null && !ed.selected!.isEffect) {
                          ed.updateSelected((c) {
                            final next = [...c.effects]..remove(e);
                            next.add(e);
                            return c.copyWith(effects: next);
                          });
                        }
                      },
                    ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  static void _aspect(BuildContext context, EditorController ed) {
    _sheet(
      context,
      ListenableBuilder(
        listenable: ed,
        builder: (context, _) => Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final a in AspectOption.values)
              ChoiceChip(
                label: Text(a.label),
                selected: ed.aspect == a,
                onSelected: (_) => ed.setAspect(a),
              ),
          ],
        ),
      ),
    );
  }

  static Future<void> _extractAudio(BuildContext context, EditorController ed) async {
    final clip = ed.selected!;
    if (!clip.hasAudio) {
      _toast(context, 'This clip has no audio');
      return;
    }
    _toast(context, 'Extracting audio...');
    final path = await const ExportService().extractAudio(clip.path);
    if (!context.mounted) return;
    if (path == null) {
      _toast(context, 'Could not extract audio');
      return;
    }
    await Share.shareXFiles([XFile(path)]);
  }
}
