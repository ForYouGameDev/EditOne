import 'package:flutter/material.dart';
import '../models/picked_media.dart';

import 'app_theme.dart';
import 'editor_screen.dart';
import 'media_picker_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  Future<void> _newProject(BuildContext context) async {
    final picked = await Navigator.of(context).push<List<PickedMedia>>(
      MaterialPageRoute(builder: (_) => const MediaPickerScreen()),
    );
    if (picked == null || picked.isEmpty || !context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EditorScreen(initialMedia: picked)),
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
                  onPressed: () => _newProject(context),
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
