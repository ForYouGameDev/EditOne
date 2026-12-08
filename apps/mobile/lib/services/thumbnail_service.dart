import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Grabs one frame of a video as a small JPEG, using the FFmpeg engine the app
/// already ships (so no extra native plugin is needed).
class ThumbnailService {
  const ThumbnailService._();

  /// Returns the JPEG path, or null if the frame could not be read.
  static Future<String?> frameAt(String videoPath, {required int timeMs, int height = 112}) async {
    try {
      final dir = await getTemporaryDirectory();
      final name = '${videoPath.hashCode}_$timeMs.jpg';
      final out = p.join(dir.path, 'thumb_$name');
      if (await File(out).exists()) return out;

      final seconds = (timeMs / 1000).toStringAsFixed(3);
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-ss',
        seconds,
        '-i',
        videoPath,
        '-frames:v',
        '1',
        '-vf',
        'scale=-2:$height',
        '-q:v',
        '5',
        out,
      ]);
      final code = await session.getReturnCode();
      if (ReturnCode.isSuccess(code) && await File(out).exists()) return out;
    } catch (_) {
      // fall through: the timeline shows a placeholder when there is no thumbnail
    }
    return null;
  }
}
