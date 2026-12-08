import 'dart:async';
import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/aspect.dart';
import '../models/clip.dart';
import '../models/export_settings.dart';
import 'ffmpeg_command.dart';

class ExportResult {
  const ExportResult.ok(this.path) : error = null;
  const ExportResult.failed(this.error) : path = null;

  final String? path;
  final String? error;
  bool get success => path != null;
}

class ExportService {
  const ExportService();

  /// Renders the timeline. [onProgress] gets 0..1. The result is saved to the
  /// gallery as well as returned.
  Future<ExportResult> export({
    required List<VideoClip> clips,
    required ExportSettings settings,
    required AspectOption aspect,
    required double originalRatio,
    required void Function(double progress) onProgress,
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
      );
    } on ArgumentError catch (e) {
      return ExportResult.failed(e.message.toString());
    }

    final totalMs = clips.fold<int>(0, (sum, c) => sum + c.timelineMs);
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

    try {
      if (await Gal.hasAccess() || await Gal.requestAccess()) {
        if (settings.kind == ExportKind.gif) {
          await Gal.putImage(result.path!);
        } else {
          await Gal.putVideo(result.path!);
        }
      }
    } catch (_) {
      // Gallery save is best effort; the file still exists at result.path.
    }
    onProgress(1);
    return result;
  }

  void cancel() => FFmpegKit.cancel();

  /// Extracts the audio of one clip to an .m4a file and returns its path.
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
