import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';

import '../effects/effect_registry.dart';
import '../models/aspect.dart';
import '../models/clip.dart';
import '../models/effect_stack.dart';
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
    final noClipNeeded = const {'aspect', 'split', 'text', 'audio', 'clip_effects', 'video_effects'};
    final needsClip = !noClipNeeded.contains(tool.id);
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
      case 'text':
        ed.addTextClip();
        _toast(context, 'Text clip added on Text track — edit in Keyframes/Adjust');
      case 'audio':
        _pickAudio(context, ed);
      case 'transitions':
        _transitions(context, ed);
      case 'mask':
        _mask(context, ed);
      case 'chroma_key':
        _chroma(context, ed);
      case 'color_grade':
        _colorGrade(context, ed);
      case 'speed_ramp':
        _speedRamp(context, ed);
      case 'overlay' || 'overlay_clip':
        _toast(context, 'Add media, then move clip to Overlay track (coming: drag between tracks)');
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

  /// Effects live on their own layer. The list comes from [EffectRegistry], so
  /// adding an effect there is all that is needed for it to appear here.
  static void _effects(BuildContext context, EditorController ed) {
    if (!ed.hasClips) {
      _toast(context, 'Add a video or photo first');
      return;
    }
    final cats = EffectRegistry.categories;
    _sheet(
      context,
      DefaultTabController(
        length: cats.length,
        child: SizedBox(
          height: 300,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Effects', style: TextStyle(fontSize: 16)),
              const SizedBox(height: 2),
              const Text(
                'Tap an effect to add it on the Effects layer at the playhead. '
                'Drag it on the timeline to move it, drag its edges to change the length.',
                style: TextStyle(color: AppColors.textDim, fontSize: 12),
              ),
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                indicatorColor: AppColors.accent,
                tabs: [for (final c in cats) Tab(text: c)],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    for (final c in cats)
                      SingleChildScrollView(
                        padding: const EdgeInsets.only(top: 12),
                        child: Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            for (final e in EffectRegistry.inCategory(c))
                              ActionChip(
                                label: Text(e.label),
                                onPressed: () {
                                  ed.addEffect(e.id);
                                  Navigator.of(context).pop();
                                },
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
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


  static Future<void> _pickAudio(BuildContext context, EditorController ed) async {
    final files = await ImagePicker().pickMultipleMedia();
    if (files.isEmpty) return;
    final n = await ed.addAudio([for (final f in files) f.path]);
    if (!context.mounted) return;
    _toast(context, n > 0 ? 'Added $n clip(s) to Audio track' : 'Could not read audio from those files');
  }

  static void _transitions(BuildContext context, EditorController ed) {
    _sheet(
      context,
      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final t in TransitionType.values)
            ActionChip(
              label: Text(t.label),
              onPressed: () {
                ed.setTransitionOut(t);
                Navigator.pop(context);
                _toast(context, '${t.label} applied on clip out');
              },
            ),
        ],
      ),
    );
  }

  static void _mask(BuildContext context, EditorController ed) {
    final cur = ed.selected?.mask ?? const ClipMask();
    _sheet(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Mask', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              for (final s in MaskShape.values)
                ChoiceChip(
                  label: Text(s.name),
                  selected: cur.shape == s,
                  onSelected: (_) {
                    ed.setMask(cur.copyWith(shape: s));
                    Navigator.pop(context);
                  },
                ),
            ],
          ),
        ],
      ),
    );
  }

  static void _chroma(BuildContext context, EditorController ed) {
    var key = ed.selected?.chromaKey ?? const ChromaKey();
    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              title: const Text('Enable chroma key'),
              value: key.enabled,
              onChanged: (v) {
                setState(() => key = key.copyWith(enabled: v));
                ed.setChromaKey(key);
              },
            ),
            Text('Similarity ${key.similarity.toStringAsFixed(2)}'),
            Slider(
              value: key.similarity,
              min: 0.01,
              max: 0.5,
              onChanged: (v) => setState(() => key = key.copyWith(similarity: v)),
              onChangeEnd: (v) => ed.setChromaKey(key.copyWith(similarity: v)),
            ),
            Text('Blend ${key.blend.toStringAsFixed(2)}'),
            Slider(
              value: key.blend,
              min: 0.0,
              max: 0.5,
              onChanged: (v) => setState(() => key = key.copyWith(blend: v)),
              onChangeEnd: (v) => ed.setChromaKey(key.copyWith(blend: v)),
            ),
          ],
        ),
      ),
    );
  }

  static void _colorGrade(BuildContext context, EditorController ed) {
    var g = ed.selected?.colorGrade ?? const ColorGrade();
    Widget row(String label, double v, double min, double max, void Function(double) set,
        void Function(double) done, StateSetter setState) {
      return Row(children: [
        SizedBox(width: 100, child: Text(label, style: const TextStyle(fontSize: 12))),
        Expanded(
          child: Slider(value: v, min: min, max: max, onChanged: (x) => setState(() => set(x)), onChangeEnd: done),
        ),
      ]);
    }
    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Color grade', style: TextStyle(fontSize: 16)),
            row('Exposure', g.exposure, -1, 1, (x) => g = g.copyWith(exposure: x),
                (x) => ed.setColorGrade(g), setState),
            row('Temperature', g.temperature, -1, 1, (x) => g = g.copyWith(temperature: x),
                (x) => ed.setColorGrade(g), setState),
            row('Tint', g.tint, -1, 1, (x) => g = g.copyWith(tint: x),
                (x) => ed.setColorGrade(g), setState),
            row('Vignette', g.vignette, 0, 1, (x) => g = g.copyWith(vignette: x),
                (x) => ed.setColorGrade(g), setState),
          ],
        ),
      ),
    );
  }

  static void _speedRamp(BuildContext context, EditorController ed) {
    var ramp = ed.selected?.speedRamp ?? const SpeedRamp();
    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) => Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            SwitchListTile(
              title: const Text('Enable speed ramp'),
              value: ramp.enabled,
              onChanged: (v) {
                setState(() => ramp = ramp.copyWith(enabled: v));
                ed.setSpeedRamp(ramp);
              },
            ),
            Text('Start ${ramp.startSpeed.toStringAsFixed(2)}x'),
            Slider(
              value: ramp.startSpeed.clamp(0.25, 4),
              min: 0.25,
              max: 4,
              onChanged: (v) => setState(() => ramp = ramp.copyWith(startSpeed: v)),
              onChangeEnd: (v) => ed.setSpeedRamp(ramp.copyWith(startSpeed: v)),
            ),
            Text('End ${ramp.endSpeed.toStringAsFixed(2)}x'),
            Slider(
              value: ramp.endSpeed.clamp(0.25, 4),
              min: 0.25,
              max: 4,
              onChanged: (v) => setState(() => ramp = ramp.copyWith(endSpeed: v)),
              onChangeEnd: (v) => ed.setSpeedRamp(ramp.copyWith(endSpeed: v)),
            ),
            const Text('Preview uses constant speed; ramp is stored for export.',
                style: TextStyle(fontSize: 11, color: AppColors.textDim)),
          ],
        ),
      ),
    );
  }
}
