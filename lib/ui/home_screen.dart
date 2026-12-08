import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'app_theme.dart';
import 'editor_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _pickAndOpen(
    BuildContext context, {
    required ImageSource source,
    required bool videosOnly,
    required bool imagesOnly,
  }) async {
    final picker = ImagePicker();
    List<XFile> files;

    if (videosOnly) {
      // Pick multiple videos.
      final single = await picker.pickVideo(source: source);
      files = single != null ? [single] : [];
      // image_picker does not have pickMultipleVideos; use pickMultipleMedia then filter,
      // or fall back to single. For better UX we use pickMultipleMedia and keep only videos.
      if (files.isEmpty && source == ImageSource.gallery) {
        final all = await picker.pickMultipleMedia();
        files = all.where((f) {
          final p = f.path.toLowerCase();
          return p.endsWith('.mp4') ||
              p.endsWith('.mov') ||
              p.endsWith('.mkv') ||
              p.endsWith('.webm') ||
              p.endsWith('.avi') ||
              p.endsWith('.3gp') ||
              p.endsWith('.m4v');
        }).toList();
      }
    } else if (imagesOnly) {
      if (source == ImageSource.camera) {
        final single = await picker.pickImage(source: source);
        files = single != null ? [single] : [];
      } else {
        final all = await picker.pickMultiImage();
        files = all;
      }
    } else {
      files = await picker.pickMultipleMedia();
    }

    if (files.isEmpty || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(initialPaths: [for (final f in files) f.path]),
      ),
    );
  }

  void _showMediaPicker(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.panel,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'New project',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 16),

                // ── Photos section ──────────────────────────────────────
                const Text('Photos', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _PickTile(
                        icon: Icons.photo_library_outlined,
                        label: 'Gallery',
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickAndOpen(context, source: ImageSource.gallery, videosOnly: false, imagesOnly: true);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _PickTile(
                        icon: Icons.camera_alt_outlined,
                        label: 'Camera',
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickAndOpen(context, source: ImageSource.camera, videosOnly: false, imagesOnly: true);
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ── Videos section ──────────────────────────────────────
                const Text('Videos', style: TextStyle(color: AppColors.textDim, fontSize: 13)),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _PickTile(
                        icon: Icons.video_library_outlined,
                        label: 'Gallery',
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickAndOpen(context, source: ImageSource.gallery, videosOnly: true, imagesOnly: false);
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: _PickTile(
                        icon: Icons.videocam_outlined,
                        label: 'Camera',
                        onTap: () {
                          Navigator.pop(ctx);
                          _pickAndOpen(context, source: ImageSource.camera, videosOnly: true, imagesOnly: false);
                        },
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 20),

                // ── Mixed ───────────────────────────────────────────────
                OutlinedButton.icon(
                  onPressed: () {
                    Navigator.pop(ctx);
                    _pickAndOpen(context, source: ImageSource.gallery, videosOnly: false, imagesOnly: false);
                  },
                  icon: const Icon(Icons.perm_media_outlined),
                  label: const Text('Photos & Videos together'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.text,
                    side: const BorderSide(color: AppColors.panelHigh),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 24),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset(
                      'assets/logo/clippercut_icon.png',
                      width: 48,
                      height: 48,
                      errorBuilder: (context, error, stackTrace) => const SizedBox(width: 48, height: 48),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Text('ClipperCut', style: TextStyle(fontSize: 32, fontWeight: FontWeight.w700)),
                ],
              ),
              const SizedBox(height: 4),
              const Text('Video & photo editor', style: TextStyle(color: AppColors.textDim)),
              const Spacer(),
              SizedBox(
                width: double.infinity,
                height: 64,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () => _showMediaPicker(context),
                  icon: const Icon(Icons.add),
                  label: const Text('New project', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }
}

class _PickTile extends StatelessWidget {
  const _PickTile({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 18),
        decoration: BoxDecoration(
          color: AppColors.panelHigh,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          children: [
            Icon(icon, size: 28),
            const SizedBox(height: 8),
            Text(label, style: const TextStyle(fontSize: 13)),
          ],
        ),
      ),
    );
  }
}
