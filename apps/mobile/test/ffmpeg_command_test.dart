import 'package:flutter_test/flutter_test.dart';
import 'package:clippercut/effects/effect_registry.dart';
import 'package:clippercut/models/aspect.dart';
import 'package:clippercut/models/clip.dart';
import 'package:clippercut/models/export_settings.dart';
import 'package:clippercut/services/ffmpeg_command.dart';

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
      expect(fc, contains('concat=n=2:v=1:a=1[vcat][aout]'));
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

  group('effects layer', () {
    VideoClip fx(String id, String effectId, int start, int dur) => VideoClip(
          id: id,
          path: '',
          sourceDurationMs: dur,
          outMs: dur,
          timelineStartMs: start,
          isEffect: true,
          hasAudio: false,
          effectId: effectId,
        );

    String graph(List<String> args) => args[args.indexOf('-filter_complex') + 1];

    test('no effects: video maps straight from the concat', () {
      final args = FfmpegCommand.export(
        clips: [clip('1')],
        settings: const ExportSettings(),
        aspect: AspectOption.r16x9,
        outputPath: '/o.mp4',
      );
      expect(args, containsAllInOrder(['-map', '[vcat]', '-map', '[aout]']));
    });

    test('effect becomes a time-limited overlay and is mapped last', () {
      final args = FfmpegCommand.export(
        clips: [clip('1')],
        settings: const ExportSettings(),
        aspect: AspectOption.r16x9,
        outputPath: '/o.mp4',
        effects: [fx('e1', 'blur', 1000, 2000)],
      );
      final g = graph(args);
      expect(g, contains('trim=start=1.000:end=3.000'));
      expect(g, contains('boxblur'));
      expect(g, contains('overlay=eof_action=pass'));
      expect(args, containsAllInOrder(['-map', '[fxo0]']));
    });

    test('two effects chain one after the other', () {
      final args = FfmpegCommand.export(
        clips: [clip('1')],
        settings: const ExportSettings(),
        aspect: AspectOption.r16x9,
        outputPath: '/o.mp4',
        effects: [fx('e1', 'blur', 0, 1000), fx('e2', 'glitch', 500, 1000)],
      );
      final g = graph(args);
      expect(g, contains('[vcat]split=2[fxm0][fxb0]'));
      expect(g, contains('[fxo0]split=2[fxm1][fxb1]'));
      expect(args, containsAllInOrder(['-map', '[fxo1]']));
    });

    test('unknown effect id is skipped', () {
      final args = FfmpegCommand.export(
        clips: [clip('1')],
        settings: const ExportSettings(),
        aspect: AspectOption.r16x9,
        outputPath: '/o.mp4',
        effects: [fx('e1', 'does_not_exist', 0, 1000)],
      );
      expect(args, containsAllInOrder(['-map', '[vcat]']));
    });

    test('effects also apply to GIF export', () {
      final args = FfmpegCommand.export(
        clips: [clip('1')],
        settings: const ExportSettings(kind: ExportKind.gif),
        aspect: AspectOption.r16x9,
        outputPath: '/o.gif',
        effects: [fx('e1', 'negative', 0, 1000)],
      );
      expect(graph(args), contains('[fxo0]fps=15'));
    });

    test('every registry effect has a unique id and a filter', () {
      final ids = EffectRegistry.all.map((e) => e.id).toList();
      expect(ids.toSet().length, ids.length);
      expect(ids.length, greaterThanOrEqualTo(15));
      const ctx = EffectContext(width: 1280, height: 720, durationSeconds: 2);
      for (final e in EffectRegistry.all) {
        expect(e.filter(ctx), isNotEmpty, reason: e.id);
      }
    });

    test('legacy ClipEffect effect clips still map to a registry effect', () {
      final legacy = VideoClip(
        id: 'x',
        path: '',
        sourceDurationMs: 1000,
        isEffect: true,
        effects: const [ClipEffect.shake],
      );
      expect(legacy.registryEffectId, 'shake');
      expect(EffectRegistry.byId(legacy.registryEffectId!), isNotNull);
    });
  });

  test('effectId survives a JSON round trip', () {
    final c = VideoClip(id: 'e', path: '', sourceDurationMs: 500, isEffect: true, effectId: 'glitch');
    expect(VideoClip.fromJson(c.toJson()).effectId, 'glitch');
  });
}
