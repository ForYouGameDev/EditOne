import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/aspect.dart';
import '../models/clip.dart';
import '../models/export_settings.dart';
import 'ffmpeg_command.dart';

class ExportResult {
  const ExportResult.ok(this.path, {this.validationNote}) : error = null;
  const ExportResult.failed(this.error) : path = null, validationNote = null;

  final String? path;
  final String? error;
  final String? validationNote;
  bool get success => path != null;
}

class ExportService {
  const ExportService();

  /// Renders the timeline. [onProgress] gets 0..1. Supports cancel via [cancel].
  Future<ExportResult> export({
    required List<VideoClip> clips,
    required ExportSettings settings,
    required AspectOption aspect,
    required double originalRatio,
    required void Function(double progress) onProgress,
    List<VideoClip> effects = const [],
  }) async {
    final dir = await getTemporaryDirectory();
    final ext = settings.kind == ExportKind.gif ? 'gif' : 'mp4';
    final out = p.join(
      dir.path,
      'clippercut_${DateTime.now().millisecondsSinceEpoch}.$ext',
    );

    final List<String> args;
    try {
      args = FfmpegCommand.export(
        clips: clips,
        settings: settings,
        aspect: aspect,
        outputPath: out,
        originalRatio: originalRatio,
        effects: effects,
      );
    } on ArgumentError catch (e) {
      return ExportResult.failed(e.message.toString());
    }

    final totalMs = clips
        .where((c) => !c.isEffect && !c.isText && c.path.isNotEmpty)
        .fold<int>(0, (sum, c) => sum + c.timelineMs);
    final done = Completer<ExportResult>();

    await FFmpegKit.executeWithArgumentsAsync(
      args,
      (session) async {
        final code = await session.getReturnCode();
        if (ReturnCode.isSuccess(code)) {
          done.complete(ExportResult.ok(out));
        } else if (ReturnCode.isCancel(code)) {
          done.complete(const ExportResult.failed('Export cancelled'));
        } else {
          final logs = await session.getAllLogsAsString() ?? '';
          final tail = logs.length > 600 ? logs.substring(logs.length - 600) : logs;
          done.complete(ExportResult.failed('FFmpeg failed:\n$tail'));
        }
      },
      null,
      (stats) {
        if (totalMs > 0) {
          onProgress((stats.getTime() / totalMs).clamp(0.0, 1.0).toDouble());
        }
      },
    );

    final result = await done.future;
    if (!result.success) return result;

    // Validate output exists and probe duration/size.
    final file = File(result.path!);
    if (!await file.exists() || await file.length() < 100) {
      return const ExportResult.failed('Export file missing or empty');
    }

    String? note;
    try {
      final session = await FFprobeKit.getMediaInformation(result.path!);
      final info = session.getMediaInformation();
      final dur = double.tryParse(info?.getDuration() ?? '') ?? 0;
      final expected = totalMs / 1000.0;
      if (dur > 0 && expected > 0 && (dur - expected).abs() > expected * 0.25 + 0.5) {
        note = 'Duration ${dur.toStringAsFixed(1)}s vs expected ${expected.toStringAsFixed(1)}s';
      } else {
        note = 'OK ${dur.toStringAsFixed(1)}s, ${(await file.length() / 1024).round()} KB';
      }
    } catch (_) {
      note = 'Saved (probe skipped)';
    }

    try {
      if (await Gal.hasAccess() || await Gal.requestAccess()) {
        if (settings.kind == ExportKind.gif) {
          await Gal.putImage(result.path!);
        } else {
          await Gal.putVideo(result.path!);
        }
      }
    } catch (_) {}

    onProgress(1);
    return ExportResult.ok(result.path!, validationNote: note);
  }

  void cancel() => FFmpegKit.cancel();

  Future<String?> extractAudio(String videoPath) async {
    final dir = await getTemporaryDirectory();
    final out = p.join(dir.path, 'audio_${DateTime.now().millisecondsSinceEpoch}.m4a');
    final session = await FFmpegKit.executeWithArguments(
      FfmpegCommand.extractAudio(videoPath, out),
    );
    final code = await session.getReturnCode();
    return ReturnCode.isSuccess(code) && File(out).existsSync() ? out : null;
  }
}
