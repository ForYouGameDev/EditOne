import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/project.dart';

/// Local JSON project persistence with atomic writes.
class ProjectStore {
  const ProjectStore();

  Future<Directory> _root() async {
    final base = await getApplicationDocumentsDirectory();
    final dir = Directory(p.join(base.path, 'clippercut_projects'));
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> _fileFor(String id) async {
    final root = await _root();
    return File(p.join(root.path, '$id.json'));
  }

  Future<void> save(Project project) async {
    final file = await _fileFor(project.id);
    final tmp = File('${file.path}.tmp');
    final payload = const JsonEncoder.withIndent('  ').convert(project.toJson());
    await tmp.writeAsString(payload, flush: true);
    if (await file.exists()) await file.delete();
    await tmp.rename(file.path);
  }

  Future<Project?> load(String id) async {
    final file = await _fileFor(id);
    if (!await file.exists()) return null;
    try {
      final text = await file.readAsString();
      final map = jsonDecode(text) as Map<String, dynamic>;
      return Project.fromJson(map);
    } catch (_) {
      return null;
    }
  }

  Future<List<Project>> listRecent({int limit = 20}) async {
    final root = await _root();
    final files = await root
        .list()
        .where((e) => e is File && e.path.endsWith('.json'))
        .cast<File>()
        .toList();
    final projects = <Project>[];
    for (final f in files) {
      try {
        final map = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
        projects.add(Project.fromJson(map));
      } catch (_) {
        // skip corrupt
      }
    }
    projects.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return projects.take(limit).toList();
  }

  Future<void> delete(String id) async {
    final file = await _fileFor(id);
    if (await file.exists()) await file.delete();
  }
}
