import 'package:flutter_test/flutter_test.dart';
import 'package:opencut_mobile/models/aspect.dart';
import 'package:opencut_mobile/models/clip.dart';
import 'package:opencut_mobile/models/export_settings.dart';
import 'package:opencut_mobile/services/ffmpeg_command.dart';

VideoClip clip(String id, {String path = '/a.mp4', double speed = 1, bool audio = true}) =>
    VideoClip(id: id, path: path, sourceDurationMs: 10000, hasAudio: audio, speed: speed);

void main() {
  group('canvasSize', () {
    test('16:9 at 720p', () {
      final s = FfmpegCommand.canvasSize(aspect: AspectOption.r16x9, resolution: Resolution.p720);
      expect((s.width, s.height), (1280, 720));
    });

    test('9:16 at 1080p', () {
      final s = FfmpegCommand.canvasSize(aspect: AspectOption.r9x16, resolution: Resolution.p1080);
      expect((s.width, s.height), (1080, 1920));
    });

    test('always even', () {
      final s = FfmpegCommand.canvasSize(
        aspect: AspectOption.original,
        resolution: Resolution.p720,
        originalRatio: 1.7777,
      );
      expect(s.width.isEven && s.height.isEven, isTrue);
    });
  });

  group('atempoChain', () {
    test('plain speed', () => expect(FfmpegCommand.atempoChain(1.5), 'atempo=1.5000'));
    test('4x chains two filters', () => expect(FfmpegCommand.atempoChain(4), 'atempo=2.0,atempo=2.0000'));
    test('0.25x chains two filters', () => expect(FfmpegCommand.atempoChain(0.25), 'atempo=0.5,atempo=0.5000'));
  });

  group('export', () {
    test('empty timeline throws', () {
      expect(
        () => FfmpegCommand.export(
          clips: const [],
          settings: const ExportSettings(),
          aspect: AspectOption.original,
          outputPath: '/o.mp4',
        ),
        throwsArgumentError,
      );
    });

    test('two clips from one file use a single input and concat', () {
      final args = FfmpegCommand.export(
        clips: [clip('1'), clip('2')],
        settings: const ExportSettings(),
        aspect: AspectOption.r16x9,
        outputPath: '/o.mp4',
      );
      expect(args.where((a) => a == '-i').length, 1);
      final fc = args[args.indexOf('-filter_complex') + 1];
      expect(fc, contains('concat=n=2:v=1:a=1[vout][aout]'));
      expect(args.last, '/o.mp4');
      expect(args, containsAllInOrder(['-b:v', '10M']));
    });

    test('clip without audio gets silent audio', () {
      final args = FfmpegCommand.export(
        clips: [clip('1', audio: false)],
        settings: const ExportSettings(),
        aspect: AspectOption.r16x9,
        outputPath: '/o.mp4',
      );
      expect(args[args.indexOf('-filter_complex') + 1], contains('anullsrc'));
    });

    test('gif has no audio mapping', () {
      final args = FfmpegCommand.export(
        clips: [clip('1')],
        settings: const ExportSettings(kind: ExportKind.gif),
        aspect: AspectOption.r16x9,
        outputPath: '/o.gif',
      );
      expect(args, isNot(contains('[aout]')));
      expect(args.last, '/o.gif');
    });
  });
}
