import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

class PreparedPhoto {
  const PreparedPhoto({required this.path, required this.width, required this.height});

  final String path;
  final int width;
  final int height;

  double get ratio => height == 0 ? 16 / 9 : width / height;
}

/// Turns a picked photo (JPG, PNG, HEIC, WebP...) into an upright PNG that
/// FFmpeg can always read. Flutter's own decoder applies the EXIF rotation, so
/// phone photos do not end up sideways. Very large photos are scaled down.
class PhotoService {
  const PhotoService._();

  static const int _maxSide = 2560;

  static Future<PreparedPhoto?> prepare(String path) async {
    try {
      final bytes = await File(path).readAsBytes();
      var codec = await ui.instantiateImageCodec(bytes);
      var image = (await codec.getNextFrame()).image;

      final longest = math.max(image.width, image.height);
      if (longest > _maxSide) {
        final scale = _maxSide / longest;
        final w = (image.width * scale).round();
        final h = (image.height * scale).round();
        image.dispose();
        codec.dispose();
        codec = await ui.instantiateImageCodec(bytes, targetWidth: w, targetHeight: h);
        image = (await codec.getNextFrame()).image;
      }

      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final width = image.width;
      final height = image.height;
      image.dispose();
      codec.dispose();
      if (data == null) return null;

      final dir = await getTemporaryDirectory();
      final out = p.join(dir.path, 'photo_${DateTime.now().microsecondsSinceEpoch}.png');
      await File(out).writeAsBytes(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes));
      return PreparedPhoto(path: out, width: width, height: height);
    } catch (_) {
      return null;
    }
  }
}
