import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:video_player/video_player.dart';

import '../models/aspect.dart';
import '../models/clip.dart';
import '../models/export_settings.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';
import 'export_sheet.dart';
import 'timeline_view.dart';
import 'tool_bar.dart';

class EditorScreen extends StatefulWidget {
  const EditorScreen({super.key, required this.initialPaths});

  final List<String> initialPaths;

  @override
  State<EditorScreen> createState() => _EditorScreenState();
}

class _EditorScreenState extends State<EditorScreen> {
  final EditorController _ed = EditorController();

  @override
  void initState() {
    super.initState();
    _ed.addMedia(widget.initialPaths).then((added) {
      if (added == 0 && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not read that video')),
        );
      }
    });
  }

  @override
  void dispose() {
    _ed.dispose();
    super.dispose();
  }

  Future<void> _addMedia() async {
    final files = await ImagePicker().pickMultipleMedia();
    if (files.isEmpty) return;
    await _ed.addMedia([for (final f in files) f.path]);
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final leave = !_ed.hasClips || await _confirmLeave();
        if (leave && context.mounted) Navigator.of(context).pop();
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
                  height: 150,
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
        content: const Text('Projects are not saved yet. Your edits will be lost.'),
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
          const Spacer(),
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

/// Preview of the current clip. Brightness/contrast/saturation/opacity and the
/// Mono filter are shown live; effects and the other filters render on export.
class _Preview extends StatelessWidget {
  const _Preview({required this.editor});

  final EditorController editor;

  @override
  Widget build(BuildContext context) {
    final player = editor.player;
    if (editor.isLoadingMedia || player == null || !player.value.isInitialized) {
      return const Center(child: CircularProgressIndicator());
    }
    final clip = editor.current;
    final ratio = editor.aspect.ratio ?? player.value.aspectRatio;
    Widget video = FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: player.value.size.width,
        height: player.value.size.height,
        child: VideoPlayer(player),
      ),
    );
    if (clip != null) {
      video = ColorFiltered(colorFilter: _colorFilter(clip), child: video);
      if (clip.opacity < 1) video = Opacity(opacity: clip.opacity, child: video);
    }
    return Center(
      child: AspectRatio(
        aspectRatio: ratio,
        child: ColoredBox(color: Colors.black, child: video),
      ),
    );
  }

  ColorFilter _colorFilter(VideoClip c) {
    final sat = c.filter == ClipFilter.mono ? 0.0 : c.saturation;
    // saturation matrix
    const lr = 0.2126, lg = 0.7152, lb = 0.0722;
    final inv = 1 - sat;
    final con = c.contrast;
    final bri = c.brightness * 255;
    final t = 128 * (1 - con) + bri;
    return ColorFilter.matrix([
      (lr * inv + sat) * con, lg * inv * con, lb * inv * con, 0, t,
      lr * inv * con, (lg * inv + sat) * con, lb * inv * con, 0, t,
      lr * inv * con, lg * inv * con, (lb * inv + sat) * con, 0, t,
      0, 0, 0, 1, 0,
    ]);
  }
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

/// Left column next to the timeline: "Mute clip" like CapCut.
class _SideButtons extends StatelessWidget {
  const _SideButtons({required this.editor});

  final EditorController editor;

  @override
  Widget build(BuildContext context) {
    final sel = editor.selected;
    final muted = sel != null && sel.volume == 0;
    return SizedBox(
      width: 64,
      child: Padding(
        padding: const EdgeInsets.only(top: 22),
        child: Column(
          children: [
            InkWell(
              onTap: sel == null
                  ? null
                  : () => editor.updateSelected((c) => c.copyWith(volume: muted ? 1.0 : 0.0)),
              child: Column(
                children: [
                  Icon(muted ? Icons.volume_off_outlined : Icons.volume_up_outlined,
                      color: sel == null ? AppColors.textDim : AppColors.text),
                  const SizedBox(height: 2),
                  Text(muted ? 'Unmute' : 'Mute\nclip',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 10, height: 1.1)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
