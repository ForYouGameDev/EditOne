import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../models/export_settings.dart';
import '../services/export_service.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';

/// Export settings sheet, modelled on CapCut's: Video/GIF tabs, resolution,
/// frame rate, optical flow, bitrate and an estimated file size.
Future<void> showExportSheet(BuildContext context, EditorController ed) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.panel,
    showDragHandle: true,
    builder: (_) => _ExportSheet(editor: ed),
  );
}

class _ExportSheet extends StatefulWidget {
  const _ExportSheet({required this.editor});

  final EditorController editor;

  @override
  State<_ExportSheet> createState() => _ExportSheetState();
}

class _ExportSheetState extends State<_ExportSheet> {
  final _service = const ExportService();
  double? _progress; // null = not exporting
  String? _error;

  EditorController get ed => widget.editor;
  ExportSettings get s => ed.exportSettings;

  void _set(ExportSettings next) => setState(() => ed.setExportSettings(next));

  Future<void> _export() async {
    await ed.pause();
    setState(() {
      _progress = 0;
      _error = null;
    });
    final result = await _service.export(
      clips: ed.clips,
      effects: ed.effectClips,
      settings: s,
      aspect: ed.aspect,
      originalRatio: ed.originalRatio,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );
    if (!mounted) return;
    setState(() => _progress = null);
    if (result.success) {
      if (result.validationNote != null && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(result.validationNote!)));
      }
      final messenger = ScaffoldMessenger.of(context);
      Navigator.pop(context);
      messenger.showSnackBar(
        SnackBar(
          content: const Text('Saved to your gallery'),
          action: SnackBarAction(
            label: 'Share',
            onPressed: () => Share.shareXFiles([XFile(result.path!)]),
          ),
        ),
      );
    } else {
      setState(() => _error = result.error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final seconds = ed.totalMs / 1000.0;
    final resIndex = Resolution.values.indexOf(s.resolution);
    final fpsIndex = ExportSettings.fpsOptions.indexOf(s.fps);
    final brIndex = ExportSettings.bitrateOptions.indexOf(s.bitrateMbps);
    final isGif = s.kind == ExportKind.gif;
    final exporting = _progress != null;

    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              _KindTab('Video', s.kind == ExportKind.video, () => _set(s.copyWith(kind: ExportKind.video))),
              const SizedBox(width: 20),
              _KindTab('GIF', isGif, () => _set(s.copyWith(kind: ExportKind.gif))),
            ]),
            const SizedBox(height: 16),
            if (!isGif) ...[
              _SwitchRow(
                title: 'AI ultra HD',
                subtitle: 'Sharper output. For now this is a basic upscale + sharpen filter, '
                    'not a real AI model.',
                value: s.aiUhd,
                onChanged: exporting ? null : (v) => _set(s.copyWith(aiUhd: v)),
              ),
              _SliderRow(
                title: 'Resolution',
                hint: 'Most social apps use 1080p',
                labels: [for (final r in Resolution.values) r.label],
                index: resIndex,
                onChanged: exporting
                    ? null
                    : (i) {
                        final r = Resolution.values[i];
                        // Moving resolution also moves bitrate to its recommended value.
                        _set(s.copyWith(resolution: r, bitrateMbps: r.recommendedMbps));
                      },
              ),
              _SliderRow(
                title: 'Frame rate',
                hint: 'Smoother playback',
                labels: [for (final f in ExportSettings.fpsOptions) '$f'],
                index: fpsIndex,
                onChanged: exporting ? null : (i) => _set(s.copyWith(fps: ExportSettings.fpsOptions[i])),
              ),
              _SwitchRow(
                title: 'Optical flow',
                subtitle: 'Make video playback smoother. Slow to export.',
                value: s.opticalFlow,
                onChanged: exporting ? null : (v) => _set(s.copyWith(opticalFlow: v)),
              ),
              _SliderRow(
                title: 'Bitrate (Mbps)',
                hint: 'Recommended (${s.resolution.recommendedMbps})',
                labels: [for (final b in ExportSettings.bitrateOptions) '$b'],
                index: brIndex,
                onChanged: exporting
                    ? null
                    : (i) => _set(s.copyWith(bitrateMbps: ExportSettings.bitrateOptions[i])),
              ),
              const Divider(),
              Center(
                child: Text(
                  'Estimated file size: ${s.estimatedMegabytes(seconds).toStringAsFixed(0)} MB',
                  style: const TextStyle(color: AppColors.textDim),
                ),
              ),
            ] else
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'GIF export: 480px wide, 15 fps, no audio.',
                  style: TextStyle(color: AppColors.textDim),
                ),
              ),
            const SizedBox(height: 16),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Text(_error!, style: const TextStyle(color: Colors.redAccent, fontSize: 12)),
              ),
            if (exporting) ...[
              LinearProgressIndicator(value: _progress == 0 ? null : _progress),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Exporting ${(_progress! * 100).round()}%'),
                  TextButton(onPressed: _service.cancel, child: const Text('Cancel')),
                ],
              ),
            ] else
              SizedBox(
                width: double.infinity,
                height: 48,
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.black,
                  ),
                  onPressed: ed.hasClips ? _export : null,
                  child: const Text('Export', style: TextStyle(fontWeight: FontWeight.w600)),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _KindTab extends StatelessWidget {
  const _KindTab(this.label, this.active, this.onTap);

  final String label;
  final bool active;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.only(bottom: 4),
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(color: active ? AppColors.accent : Colors.transparent, width: 2),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: active ? AppColors.text : AppColors.textDim,
          ),
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({required this.title, required this.subtitle, required this.value, required this.onChanged});

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontSize: 15)),
            const SizedBox(height: 2),
            Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.textDim)),
          ]),
        ),
        Switch(value: value, onChanged: onChanged),
      ]),
    );
  }
}

class _SliderRow extends StatelessWidget {
  const _SliderRow({
    required this.title,
    required this.hint,
    required this.labels,
    required this.index,
    required this.onChanged,
  });

  final String title;
  final String hint;
  final List<String> labels;
  final int index;
  final ValueChanged<int>? onChanged;

  @override
  Widget build(BuildContext context) {
    final safeIndex = index < 0 ? 0 : index;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text(title, style: const TextStyle(fontSize: 15)),
          const Spacer(),
          Text(hint, style: const TextStyle(fontSize: 12, color: AppColors.textDim)),
        ]),
        Slider(
          value: safeIndex.toDouble(),
          min: 0,
          max: (labels.length - 1).toDouble(),
          divisions: labels.length - 1,
          onChanged: onChanged == null ? null : (v) => onChanged!(v.round()),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [for (final l in labels) Text(l, style: const TextStyle(fontSize: 12, color: AppColors.textDim))],
        ),
      ]),
    );
  }
}
