import 'dart:io';

import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';

/// What we need to know about a source file before it goes on the timeline.
class MediaInfo {
  const MediaInfo({
    required this.durationMs,
    required this.width,
    required this.height,
    required this.hasAudio,
    this.isImage = false,
  });

  final int durationMs;
  final int width;
  final int height;
  final bool hasAudio;
  final bool isImage;

  double get ratio => height == 0 ? 16 / 9 : width / height;
}

class MediaProbe {
  const MediaProbe._();

  /// Default duration for still images on the timeline (3 seconds).
  static const int defaultImageDurationMs = 3000;

  /// Reads duration, size and whether an audio stream exists.
  /// Supports both videos and still images (jpg/png/webp/heic etc.).
  /// Returns null only if the file cannot be read at all.
  static Future<MediaInfo?> probe(String path) async {
    try {
      final session = await FFprobeKit.getMediaInformation(path);
      final info = session.getMediaInformation();
      if (info == null) {
        // Fallback for some image formats FFprobe struggles with.
        return await _fallbackImage(path);
      }

      final seconds = double.tryParse(info.getDuration() ?? '') ?? 0;
      var width = 0;
      var height = 0;
      var hasAudio = false;
      var hasVideo = false;

      for (final s in info.getStreams()) {
        final type = s.getType();
        if (type == 'video' && width == 0) {
          width = s.getWidth() ?? 0;
          height = s.getHeight() ?? 0;
          hasVideo = true;
        } else if (type == 'audio') {
          hasAudio = true;
        }
      }

      // Audio-only file (music / voice).
      if (!hasVideo && hasAudio && seconds > 0) {
        return MediaInfo(
          durationMs: (seconds * 1000).round(),
          width: 0,
          height: 0,
          hasAudio: true,
          isImage: false,
        );
      }

      // Still image: no (or zero) duration, or only image stream.
      final isImage = !hasVideo || seconds <= 0.05;
      if (isImage) {
        if (width == 0 || height == 0) {
          final fb = await _fallbackImage(path);
          if (fb != null) return fb;
          // Still accept with default size so the clip appears.
          width = width == 0 ? 1080 : width;
          height = height == 0 ? 1920 : height;
        }
        return MediaInfo(
          durationMs: defaultImageDurationMs,
          width: width,
          height: height,
          hasAudio: false,
          isImage: true,
        );
      }

      if (seconds <= 0 || width == 0) return null;
      return MediaInfo(
        durationMs: (seconds * 1000).round(),
        width: width,
        height: height,
        hasAudio: hasAudio,
        isImage: false,
      );
    } catch (_) {
      return await _fallbackImage(path);
    }
  }

  /// Last-resort path for pure image files when FFprobe fails.
  static Future<MediaInfo?> _fallbackImage(String path) async {
    final lower = path.toLowerCase();
    const imageExts = ['.jpg', '.jpeg', '.png', '.webp', '.heic', '.heif', '.bmp', '.gif'];
    final isLikelyImage = imageExts.any(lower.endsWith);
    if (!isLikelyImage && !await File(path).exists()) return null;

    // We cannot read pixel size without extra packages; use a sensible default.
    // The timeline and export will still work; preview uses the file directly.
    return const MediaInfo(
      durationMs: defaultImageDurationMs,
      width: 1080,
      height: 1920,
      hasAudio: false,
      isImage: true,
    );
  }
}
