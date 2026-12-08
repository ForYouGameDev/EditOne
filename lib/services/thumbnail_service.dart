import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffmpeg_kit.dart';
import 'package:ffmpeg_kit_flutter_new/return_code.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Grabs one frame of a video as a small JPEG, or returns the image itself
/// when the source is a still photo.
class ThumbnailService {
  const ThumbnailService._();

  static bool _isImagePath(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.jpg') ||
        lower.endsWith('.jpeg') ||
        lower.endsWith('.png') ||
        lower.endsWith('.webp') ||
        lower.endsWith('.heic') ||
        lower.endsWith('.heif') ||
        lower.endsWith('.bmp') ||
        lower.endsWith('.gif');
  }

  /// Returns a path suitable for FileImage, or null on failure.
  static Future<String?> frameAt(String mediaPath, {required int timeMs, int height = 112}) async {
    try {
      // Still images: use the file directly (no FFmpeg needed).
      if (_isImagePath(mediaPath)) {
        if (await File(mediaPath).exists()) return mediaPath;
        return null;
      }

      final dir = await getTemporaryDirectory();
      final name = '${mediaPath.hashCode}_$timeMs.jpg';
      final out = p.join(dir.path, 'thumb_$name');
      if (await File(out).exists()) return out;

      final seconds = (timeMs / 1000).toStringAsFixed(3);
      final session = await FFmpegKit.executeWithArguments([
        '-y',
        '-ss',
        seconds,
        '-i',
        mediaPath,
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
