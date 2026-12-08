import 'package:ffmpeg_kit_flutter_new/ffprobe_kit.dart';

/// What we need to know about a source file before it goes on the timeline.
class MediaInfo {
  const MediaInfo({
    required this.durationMs,
    required this.width,
    required this.height,
    required this.hasAudio,
  });

  final int durationMs;
  final int width;
  final int height;
  final bool hasAudio;

  double get ratio => height == 0 ? 16 / 9 : width / height;
}

class MediaProbe {
  const MediaProbe._();

  /// Reads duration, size and whether an audio stream exists. Returns null if
  /// the file cannot be read.
  static Future<MediaInfo?> probe(String path) async {
    final session = await FFprobeKit.getMediaInformation(path);
    final info = session.getMediaInformation();
    if (info == null) return null;

    final seconds = double.tryParse(info.getDuration() ?? '') ?? 0;
    var width = 0;
    var height = 0;
    var hasAudio = false;
    for (final s in info.getStreams()) {
      final type = s.getType();
      if (type == 'video' && width == 0) {
        width = s.getWidth() ?? 0;
        height = s.getHeight() ?? 0;
      } else if (type == 'audio') {
        hasAudio = true;
      }
    }
    if (seconds <= 0 || width == 0) return null;
    return MediaInfo(
      durationMs: (seconds * 1000).round(),
      width: width,
      height: height,
      hasAudio: hasAudio,
    );
  }
}
