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
    const noClipNeeded = {'aspect', 'split', 'text', 'audio', 'clip_effects', 'video_effects', 'beats', 'captions', 'stickers', 'text_style'};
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
      case 'flip':
        _flip(context, ed);
      case 'ripple_delete':
        ed.deleteSelected(ripple: true);
        _toast(context, 'Clip removed (ripple)');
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
      case 'remove_bg':
        _removeBg(context, ed);
      case 'freeze':
        ed.freezeFrame();
        _toast(context, 'Freeze frame added at playhead');
      case 'crop':
        _crop(context, ed);
      case 'transform':
        _transform(context, ed);
      case 'replace':
        _replace(context, ed);
      case 'motion_blur':
        ed.updateSelected((c) {
          final next = [...c.effects];
          if (!next.contains(ClipEffect.blur)) next.add(ClipEffect.blur);
          return c.copyWith(effects: next);
        });
        _toast(context, 'Blur effect toggled on clip');
      case 'overlay_clip':
        _toast(context, 'Use Overlay track — add media then drag on timeline');
      case 'text':
        ed.addTextClip();
        _textStyle(context, ed);
      case 'text_style':
        _textStyle(context, ed);
      case 'beats':
        ed.addMarkerAtPlayhead(label: 'Beat');
        _toast(context, 'Marker at playhead');
      case 'zoom_cut':
        ed.applyZoomCut();
        _toast(context, 'Zoom cut keyframes added');
      case 'captions':
        _captions(context, ed);
      case 'stickers':
        _stickers(context, ed);
      case 'audio_fade':
        _audioFade(context, ed);
      case 'reduce_noise':
        ed.toggleDenoise();
        _toast(context, 'Denoise toggled on clip');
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


  static void _removeBg(BuildContext context, EditorController ed) {
    var key = ed.selected?.chromaKey ??
        const ChromaKey(enabled: true, similarity: 0.12, blend: 0.08);
    if (!key.enabled) {
      key = key.copyWith(enabled: true);
    }
    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Remove background',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 4),
              const Text(
                'Color-key removal (best on green/blue screens). Full AI matting needs an on-device model later.',
                style: TextStyle(fontSize: 12, color: AppColors.textDim),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Enable remove BG'),
                value: key.enabled,
                onChanged: (v) {
                  setState(() => key = key.copyWith(enabled: v));
                  ed.enableRemoveBg(
                    enabled: v,
                    similarity: key.similarity,
                    blend: key.blend,
                    hue: key.hue,
                  );
                },
              ),
              const Text('Key color preset'),
              Wrap(
                spacing: 8,
                children: [
                  for (final entry in <(String, double)>[
                    ('Green', 120),
                    ('Blue', 220),
                    ('Black', 0),
                    ('White', 0),
                  ])
                    ActionChip(
                      label: Text(entry.$1),
                      onPressed: () {
                        setState(() => key = key.copyWith(enabled: true, hue: entry.$2));
                        ed.enableRemoveBg(
                          enabled: true,
                          hue: entry.$2,
                          similarity: key.similarity,
                          blend: key.blend,
                        );
                      },
                    ),
                ],
              ),
              Text('Similarity ${key.similarity.toStringAsFixed(2)}'),
              Slider(
                value: key.similarity.clamp(0.01, 0.5),
                min: 0.01,
                max: 0.5,
                onChanged: (v) => setState(() => key = key.copyWith(similarity: v)),
                onChangeEnd: (v) => ed.enableRemoveBg(
                  enabled: true,
                  similarity: v,
                  blend: key.blend,
                  hue: key.hue,
                ),
              ),
              Text('Edge blend ${key.blend.toStringAsFixed(2)}'),
              Slider(
                value: key.blend.clamp(0.0, 0.5),
                min: 0.0,
                max: 0.5,
                onChanged: (v) => setState(() => key = key.copyWith(blend: v)),
                onChangeEnd: (v) => ed.enableRemoveBg(
                  enabled: true,
                  similarity: key.similarity,
                  blend: v,
                  hue: key.hue,
                ),
              ),
              const Text('Applies on export.',
                  style: TextStyle(fontSize: 11, color: AppColors.textDim)),
            ],
          );
        },
      ),
    );
  }

  static void _crop(BuildContext context, EditorController ed) {
    var mask = ed.selected?.mask ??
        const ClipMask(shape: MaskShape.rectangle, width: 0.85, height: 0.85);
    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Crop / mask', style: TextStyle(fontSize: 16)),
              Text('Width ${mask.width.toStringAsFixed(2)}'),
              Slider(
                value: mask.width.clamp(0.2, 1.0),
                min: 0.2,
                max: 1.0,
                onChanged: (v) =>
                    setState(() => mask = mask.copyWith(shape: MaskShape.rectangle, width: v)),
                onChangeEnd: (v) =>
                    ed.setMask(mask.copyWith(shape: MaskShape.rectangle, width: v)),
              ),
              Text('Height ${mask.height.toStringAsFixed(2)}'),
              Slider(
                value: mask.height.clamp(0.2, 1.0),
                min: 0.2,
                max: 1.0,
                onChanged: (v) =>
                    setState(() => mask = mask.copyWith(shape: MaskShape.rectangle, height: v)),
                onChangeEnd: (v) =>
                    ed.setMask(mask.copyWith(shape: MaskShape.rectangle, height: v)),
              ),
              TextButton(
                onPressed: () {
                  ed.setMask(const ClipMask());
                  Navigator.pop(context);
                },
                child: const Text('Reset crop'),
              ),
            ],
          );
        },
      ),
    );
  }

  static void _transform(BuildContext context, EditorController ed) {
    final c = ed.selected!;
    var scale = c.scale;
    var rot = c.rotation;
    var x = c.positionX;
    var y = c.positionY;
    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Transform', style: TextStyle(fontSize: 16)),
              Text('Scale ${scale.toStringAsFixed(2)}'),
              Slider(
                value: scale.clamp(0.1, 4),
                min: 0.1,
                max: 4,
                onChanged: (v) => setState(() => scale = v),
                onChangeEnd: (v) => ed.updateSelected((k) => k.copyWith(scale: v)),
              ),
              Text('Rotation ${rot.toStringAsFixed(0)}°'),
              Slider(
                value: rot.clamp(-180, 180),
                min: -180,
                max: 180,
                onChanged: (v) => setState(() => rot = v),
                onChangeEnd: (v) => ed.updateSelected((k) => k.copyWith(rotation: v)),
              ),
              Text('Position X ${x.toStringAsFixed(2)}'),
              Slider(
                value: x.clamp(-1, 1),
                min: -1,
                max: 1,
                onChanged: (v) => setState(() => x = v),
                onChangeEnd: (v) => ed.updateSelected((k) => k.copyWith(positionX: v)),
              ),
              Text('Position Y ${y.toStringAsFixed(2)}'),
              Slider(
                value: y.clamp(-1, 1),
                min: -1,
                max: 1,
                onChanged: (v) => setState(() => y = v),
                onChangeEnd: (v) => ed.updateSelected((k) => k.copyWith(positionY: v)),
              ),
            ],
          );
        },
      ),
    );
  }

  static Future<void> _replace(BuildContext context, EditorController ed) async {
    final files = await ImagePicker().pickMultipleMedia();
    if (files.isEmpty || ed.selected == null) return;
    final path = files.first.path;
    final lower = path.toLowerCase();
    final isImg = lower.endsWith('.png') ||
        lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.heic');
    ed.updateSelected((c) {
      return TimelineClip(
        id: c.id,
        path: path,
        assetId: c.assetId,
        trackId: c.trackId,
        sourceDurationMs: c.sourceDurationMs,
        timelineStartMs: c.timelineStartMs,
        hasAudio: c.hasAudio,
        isImage: isImg,
        inMs: c.inMs,
        outMs: c.outMs,
        speed: c.speed,
        volume: c.volume,
        opacity: c.opacity,
        filter: c.filter,
        effects: c.effects,
        keyframeTracks: c.keyframeTracks,
        chromaKey: c.chromaKey,
        mask: c.mask,
        colorGrade: c.colorGrade,
        effectId: c.effectId,
      );
    });
    if (!context.mounted) return;
    _toast(context, 'Media replaced');
  }

  static void _flip(BuildContext context, EditorController ed) {
    _sheet(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            leading: const Icon(Icons.flip),
            title: const Text('Flip horizontal'),
            onTap: () {
              ed.flipSelected(horizontal: true);
              Navigator.pop(context);
            },
          ),
          ListTile(
            leading: const Icon(Icons.flip_camera_android),
            title: const Text('Flip vertical'),
            onTap: () {
              ed.flipSelected(horizontal: false);
              Navigator.pop(context);
            },
          ),
        ],
      ),
    );
  }


  static void _textStyle(BuildContext context, EditorController ed) {
    final controller = TextEditingController(
      text: ed.selected?.titleData?.text ?? 'Title',
    );
    _sheet(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Text / templates', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            decoration: const InputDecoration(
              labelText: 'Text',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (v) {
              if (ed.selected?.isText == true) {
                ed.setTitleData((ed.selected!.titleData ?? const TitleData()).copyWith(text: v));
              } else {
                ed.addTextClip(text: v);
              }
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final e in [
                ('Hook', 'hook'),
                ('Neon', 'neon'),
                ('Subtitle', 'subtitle'),
                ('Lower third', 'lower_third'),
              ])
                ActionChip(
                  label: Text(e.$1),
                  onPressed: () {
                    ed.applyTextTemplate(e.$2);
                    if (controller.text.isNotEmpty && ed.selected?.isText == true) {
                      ed.setTitleData(
                        (ed.selected!.titleData ?? const TitleData()).copyWith(text: controller.text),
                      );
                    }
                  },
                ),
            ],
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              final v = controller.text.trim().isEmpty ? 'Title' : controller.text.trim();
              if (ed.selected?.isText == true) {
                ed.setTitleData((ed.selected!.titleData ?? const TitleData()).copyWith(text: v));
              } else {
                ed.addTextClip(text: v);
              }
              Navigator.pop(context);
            },
            child: const Text('Apply text'),
          ),
        ],
      ),
    );
  }

  static void _captions(BuildContext context, EditorController ed) {
    final controller = TextEditingController();
    _sheet(
      context,
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Captions', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          const Text(
            'Paste lines or sentences. Each becomes a text clip (manual captions — AI speech-to-text later).',
            style: TextStyle(fontSize: 12, color: AppColors.textDim),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: controller,
            maxLines: 5,
            decoration: const InputDecoration(
              hintText: 'Line one.\nLine two.\nLine three.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: () {
              ed.addCaptionsFromText(controller.text);
              Navigator.pop(context);
              _toast(context, 'Caption clips added');
            },
            child: const Text('Add caption clips'),
          ),
        ],
      ),
    );
  }

  static Future<void> _stickers(BuildContext context, EditorController ed) async {
    final files = await ImagePicker().pickMultipleMedia();
    if (files.isEmpty) return;
    await ed.addStickerFromPath(files.first.path);
    if (!context.mounted) return;
    _toast(context, 'Sticker added on Overlay track');
  }

  static void _audioFade(BuildContext context, EditorController ed) {
    var fi = (ed.selected?.audioFadeInMs ?? 0).toDouble();
    var fo = (ed.selected?.audioFadeOutMs ?? 0).toDouble();
    _sheet(
      context,
      StatefulBuilder(
        builder: (context, setState) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Audio fade', style: TextStyle(fontSize: 16)),
              Text('Fade in ${(fi / 1000).toStringAsFixed(2)}s'),
              Slider(
                value: fi.clamp(0, 3000),
                min: 0,
                max: 3000,
                onChanged: (v) => setState(() => fi = v),
                onChangeEnd: (v) => ed.setAudioFades(fadeInMs: v.round()),
              ),
              Text('Fade out ${(fo / 1000).toStringAsFixed(2)}s'),
              Slider(
                value: fo.clamp(0, 3000),
                min: 0,
                max: 3000,
                onChanged: (v) => setState(() => fo = v),
                onChangeEnd: (v) => ed.setAudioFades(fadeOutMs: v.round()),
              ),
            ],
          );
        },
      ),
    );
  }
}
