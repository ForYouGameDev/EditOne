import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

import '../models/aspect.dart';
import '../models/clip.dart';
import '../effects/effect_registry.dart';
import '../models/export_settings.dart';
import '../models/keyframe.dart';
import '../models/picked_media.dart';
import '../models/project.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';
import 'export_sheet.dart';
import 'keyframe_editor.dart';
import 'media_picker_screen.dart';
import 'timeline_view.dart';
import 'tool_bar.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({
    super.key,
    this.initialMedia = const [],
    this.existingProject,
  });

  final List<PickedMedia> initialMedia;
  final Project? existingProject;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  late final EditorController _ed;

  @override
  void initState() {
    super.initState();
    _ed = EditorController(project: widget.existingProject);
    if (widget.existingProject == null && widget.initialMedia.isNotEmpty) {
      _ed.addMedia(widget.initialMedia).then((added) {
        if (added == 0 && mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Could not read those photos/videos')),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    _ed.dispose();
    super.dispose();
  }

  Future<void> _addMedia() async {
    final picked = await Navigator.of(context).push<List<PickedMedia>>(
      MaterialPageRoute(builder: (_) => const MediaPickerScreen()),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final added = await _ed.addMedia(picked);
    if (added == 0 && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not read those files')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = !_ed.hasClips || await _confirmLeave();
        if (leave && context.mounted) {
          await _ed.saveNow();
          if (context.mounted) Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        body: SafeArea(
          child: ListenableBuilder(
            listenable: _ed,
            builder: (context, _) => Column(
              children: [
                _TopBar(editor: _ed, onClose: () => Navigator.maybePop(context)),
                Expanded(child: _Preview(editor: _ed)),
                _TransportBar(editor: _ed),
                SizedBox(
                  height: 200,
                  child: Row(
                    children: [
                      _SideButtons(editor: _ed),
                      Expanded(child: TimelineView(editor: _ed, onAddMedia: _addMedia)),
                    ],
                  ),
                ),
                EditorToolBar(editor: _ed),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<bool> _confirmLeave() async {
    final res = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Leave editor?'),
        content: const Text('Project will be autosaved. Leave?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
        ],
      ),
    );
    return res ?? false;
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.editor, required this.onClose});

  final EditorController editor;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(
        children: [
          IconButton(onPressed: onClose, icon: const Icon(Icons.close)),
          if (editor.isSaving)
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2)),
            ),
          const Spacer(),
          IconButton(
            tooltip: 'Keyframes',
            onPressed: editor.selected == null
                ? null
                : () => KeyframeEditor.open(context, editor),
            icon: const Icon(Icons.show_chart),
          ),
          InkWell(
            onTap: () => showExportSheet(context, editor),
            borderRadius: BorderRadius.circular(8),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.panelHigh,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(children: [
                Text(editor.exportSettings.resolution.label),
                const Icon(Icons.arrow_drop_up, size: 18),
              ]),
            ),
          ),
          const SizedBox(width: 10),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.accent,
              foregroundColor: Colors.black,
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            onPressed: editor.hasClips ? () => showExportSheet(context, editor) : null,
            child: const Text('Export', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.editor});

  final EditorController editor;

  @override
  Widget build(BuildContext context) {
    if (editor.isLoadingMedia) {
      return const Center(child: CircularProgressIndicator());
    }

    final clip = editor.current;
    if (clip == null) {
      return const Center(
        child: Text('Add photos or videos to start', style: TextStyle(color: AppColors.textDim)),
      );
    }

    final local = (editor.positionMs - clip.timelineStartMs).clamp(0, clip.timelineMs);
    final opacity = clip.valueAt(KeyProp.opacity, local);
    final scale = clip.valueAt(KeyProp.scale, local);
    final posX = clip.valueAt(KeyProp.positionX, local);
    final posY = clip.valueAt(KeyProp.positionY, local);
    final rotation = clip.valueAt(KeyProp.rotation, local);
    final brightness = clip.valueAt(KeyProp.brightness, local);
    final contrast = clip.valueAt(KeyProp.contrast, local);
    final saturation = clip.valueAt(KeyProp.saturation, local);

    // Effects layer: every effect active at the playhead wraps the frame.
    Widget fx(Widget frame) {
      for (final e in editor.effectsAt(editor.positionMs)) {
        final id = e.registryEffectId;
        final def = id == null ? null : EffectRegistry.byId(id);
        final preview = def?.preview;
        if (preview == null) continue;
        frame = preview(
          frame,
          EffectPreviewContext(
            localSeconds: (editor.positionMs - e.timelineStartMs) / 1000.0,
            durationSeconds: e.timelineMs / 1000.0,
          ),
        );
      }
      return frame;
    }

    Widget content;
    if (clip.isImage) {
      final ratio = editor.aspect.ratio ?? editor.originalRatio;
      content = Image.file(
        File(clip.path),
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image, size: 48)),
      );
      content = _applyLooks(content, clip, opacity, brightness, contrast, saturation);
      content = _applyTransform(content, scale, posX, posY, rotation);
      return Center(
        child: AspectRatio(
          aspectRatio: ratio,
          child: ClipRect(child: ColoredBox(color: Colors.black, child: fx(content))),
        ),
      );
    }

    if (clip.isEffect) {
      return const _PreviewMessage('Effect');
    }

    final player = editor.player;
    if (player == null || !player.value.isInitialized) {
      if (editor.previewFailed) {
        return const _PreviewMessage('Could not open this video');
      }
      return const Center(child: CircularProgressIndicator());
    }

    final ratio = editor.aspect.ratio ?? player.value.aspectRatio;
    content = FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: player.value.size.width,
        height: player.value.size.height,
        child: VideoPlayer(player),
      ),
    );
    content = _applyLooks(content, clip, opacity, brightness, contrast, saturation);
    content = _applyTransform(content, scale, posX, posY, rotation);
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: ClipRect(child: ColoredBox(color: Colors.black, child: fx(content))),
      ),
    );
  }

  Widget _applyLooks(
    Widget child,
    TimelineClip clip,
    double opacity,
    double brightness,
    double contrast,
    double saturation,
  ) {
    final sat = clip.filter == ClipFilter.mono ? 0.0 : saturation;
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final inv = 1 - sat;
    final con = contrast;
    final bri = brightness * 255;
    final t = 128 * (1 - con) + bri;
    child = ColorFiltered(
      colorFilter: ColorFilter.matrix([
        (lr * inv + sat) * con, lg * inv * con, lb * inv * con, 0, t,
        lr * inv * con, (lg * inv + sat) * con, lb * inv * con, 0, t,
        lr * inv * con, lg * inv * con, (lb * inv + sat) * con, 0, t,
        0, 0, 0, 1, 0,
      ]),
      child: child,
    );
    if (opacity < 1) child = Opacity(opacity: opacity.clamp(0.0, 1.0), child: child);
    return child;
  }

  Widget _applyTransform(Widget child, double scale, double posX, double posY, double rotationDeg) {
    return Transform(
      alignment: Alignment.center,
      transform: Matrix4.identity()
        ..translate(posX * 100, posY * 100)
        ..rotateZ(rotationDeg * math.pi / 180)
        ..scale(scale),
      child: child,
    );
  }
}

class _PreviewMessage extends StatelessWidget {
  const _PreviewMessage(this.text);

  final String text;

  @override
  Widget build(BuildContext context) =>
      Center(child: Text(text, style: const TextStyle(color: AppColors.textDim)));
}

class _TransportBar extends StatelessWidget {
  const _TransportBar({required this.editor});

  final EditorController editor;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12),
      child: Row(
        children: [
          Text(
            '${formatTime(editor.positionMs)} / ${formatTime(editor.totalMs)}',
            style: const TextStyle(fontSize: 12, color: AppColors.textDim),
          ),
          const Spacer(),
          IconButton(
            iconSize: 32,
            onPressed: editor.hasClips ? editor.togglePlay : null,
            icon: Icon(editor.isPlaying ? Icons.pause : Icons.play_arrow_outlined),
          ),
          const Spacer(),
          IconButton(onPressed: editor.canUndo ? editor.undo : null, icon: const Icon(Icons.undo)),
          IconButton(onPressed: editor.canRedo ? editor.redo : null, icon: const Icon(Icons.redo)),
        ],
      ),
    );
  }
}

class _SideButtons extends StatelessWidget {
  const _SideButtons({required this.editor});

  final EditorController editor;

  @override
  Widget build(BuildContext context) {
    final sel = editor.selected;
    final muted = sel != null && sel.volume == 0;
    return SizedBox(
      width: 56,
      child: Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(
          children: [
            InkWell(
              onTap: sel == null
                  ? null
                  : () => editor.updateSelected((c) => c.copyWith(volume: muted ? 1.0 : 0.0)),
              child: Column(
                children: [
                  Icon(muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
                      color: sel == null ? AppColors.textDim : AppColors.text, size: 20),
                  const SizedBox(height: 2),
                  Text(muted ? 'Unmute' : 'Mute',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 9, height: 1.1)),
                ],
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: sel == null
                  ? null
                  : () {
                      final prop = editor.activeKeyProp ?? KeyProp.opacity;
                      editor.addKeyframeAtPlayhead(prop);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'Keyframe added on layer · ${prop.label}',
                          ),
                          duration: const Duration(seconds: 1),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
              onLongPress: sel == null ? null : () => KeyframeEditor.open(context, editor),
              child: Column(
                children: [
                  Icon(
                    Icons.diamond,
                    size: 20,
                    color: sel == null ? AppColors.textDim : AppColors.accent,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Add KF',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 9,
                      height: 1.1,
                      color: sel == null ? AppColors.textDim : AppColors.text,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            InkWell(
              onTap: sel == null ? null : () => KeyframeEditor.open(context, editor),
              child: const Column(
                children: [
                  Icon(Icons.show_chart, size: 20),
                  SizedBox(height: 2),
                  Text('Edit KF', textAlign: TextAlign.center, style: TextStyle(fontSize: 9, height: 1.1)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
