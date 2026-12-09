import 'package:flutter/material.dart';

import '../models/picked_media.dart';
import '../models/project.dart';
import '../services/project_store.dart';
import '../state/editor_controller.dart';
import 'app_theme.dart';
import 'editor_screen.dart';
import 'media_picker_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _store = const ProjectStore();
  List<Project> _recent = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _reload();
  }

  Future<void> _reload() async {
    setState(() => _loading = true);
    try {
      final list = await _store.listRecent(limit: 12);
      if (mounted) setState(() {
        _recent = list;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _newProject() async {
    final picked = await Navigator.of(context).push<List<PickedMedia>>(
      MaterialPageRoute(builder: (_) => const MediaPickerScreen()),
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => EditorScreen(initialMedia: picked)),
    );
    _reload();
  }

  Future<void> _openProject(Project p) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => EditorScreen(existingProject: p),
      ),
    );
    _reload();
  }

  Future<void> _deleteProject(Project p) async {
    await _store.delete(p.id);
    _reload();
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
              const SizedBox(height: 16),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: Image.asset(
                      'assets/logo/clippercut_icon.png',
                      width: 48,
                      height: 48,
                      errorBuilder: (context, error, stackTrace) =>
                          const SizedBox(width: 48, height: 48),
                    ),
                  ),
                  const SizedBox(width: 14),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('ClipperCut',
                            style: TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
                        Text('Video & photo editor',
                            style: TextStyle(color: AppColors.textDim)),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh',
                    onPressed: _reload,
                    icon: const Icon(Icons.refresh),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                height: 56,
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.accent,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: _newProject,
                  icon: const Icon(Icons.add),
                  label: const Text('New project',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
                ),
              ),
              const SizedBox(height: 28),
              const Text('Recent projects',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
              const SizedBox(height: 10),
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _recent.isEmpty
                        ? const Center(
                            child: Text(
                              'No saved projects yet.\nCreate one to see it here.',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: AppColors.textDim),
                            ),
                          )
                        : ListView.separated(
                            itemCount: _recent.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final p = _recent[i];
                              final clips = p.mainClips.length;
                              final dur = (p.totalMs / 1000).toStringAsFixed(1);
                              return Material(
                                color: AppColors.panelHigh,
                                borderRadius: BorderRadius.circular(12),
                                child: ListTile(
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12)),
                                  title: Text(p.name),
                                  subtitle: Text(
                                    '$clips clip(s) · ${dur}s · ${_ago(p.updatedAt)}',
                                    style: const TextStyle(
                                        fontSize: 12, color: AppColors.textDim),
                                  ),
                                  trailing: IconButton(
                                    icon: const Icon(Icons.delete_outline, size: 20),
                                    onPressed: () => _deleteProject(p),
                                  ),
                                  onTap: () => _openProject(p),
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inHours < 1) return '${d.inMinutes}m ago';
    if (d.inDays < 1) return '${d.inHours}h ago';
    return '${d.inDays}d ago';
  }
}
