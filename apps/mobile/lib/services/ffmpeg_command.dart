import '../effects/effect_registry.dart';
import '../models/aspect.dart';
import '../models/clip.dart';
import '../models/effect_stack.dart';
import '../models/export_settings.dart';

/// Pure-Dart builder for the FFmpeg arguments used to render a project.
class FfmpegCommand {
  const FfmpegCommand._();

  static ({int width, int height}) canvasSize({
    required AspectOption aspect,
    required Resolution resolution,
    double originalRatio = 16 / 9,
  }) {
    final ratio = aspect.ratio ?? originalRatio;
    final s = resolution.shortSide;
    int w;
    int h;
    if (ratio >= 1) {
      h = s;
      w = (s * ratio).round();
    } else {
      w = s;
      h = (s / ratio).round();
    }
    return (width: _even(w), height: _even(h));
  }

  static String atempoChain(double speed) {
    final parts = <String>[];
    var s = speed;
    while (s > 2.0) {
      parts.add('atempo=2.0');
      s /= 2.0;
    }
    while (s < 0.5) {
      parts.add('atempo=0.5');
      s /= 0.5;
    }
    parts.add('atempo=${s.toStringAsFixed(4)}');
    return parts.join(',');
  }

  static List<String> export({
    required List<VideoClip> clips,
    required ExportSettings settings,
    required AspectOption aspect,
    required String outputPath,
    double originalRatio = 16 / 9,
    List<VideoClip> effects = const [],
  }) {
    // Only media clips participate in the video concat (skip pure effect/text markers).
    final media = clips.where((c) => !c.isEffect && !c.isText && c.path.isNotEmpty).toList();
    if (media.isEmpty) {
      throw ArgumentError('Nothing to export: the timeline has no media clips.');
    }

    final size = canvasSize(
      aspect: aspect,
      resolution: settings.resolution,
      originalRatio: originalRatio,
    );
    final isGif = settings.kind == ExportKind.gif;

    final inputIndex = <String, int>{};
    final imagePaths = <String>{};
    for (final c in media) {
      inputIndex.putIfAbsent(c.path, () => inputIndex.length);
      if (c.isImage) imagePaths.add(c.path);
    }

    final fc = StringBuffer();
    for (var i = 0; i < media.length; i++) {
      final c = media[i];
      final idx = inputIndex[c.path]!;
      fc.write(_videoChain(c, idx, i, size, settings));
      fc.write(';');
      if (!isGif) {
        fc.write(_audioChain(c, idx, i));
        fc.write(';');
      }
    }

    for (var i = 0; i < media.length; i++) {
      fc.write('[v$i]');
      if (!isGif) fc.write('[a$i]');
    }
    fc.write(
      'concat=n=${media.length}:v=1:a=${isGif ? 0 : 1}'
      '${isGif ? '[vcat]' : '[vcat][aout]'}',
    );

    // Effects layer: applied on top of the joined video, each only between its
    // own start and end time.
    final fx = _effectChain(effects, size, 'vcat');
    if (fx.chain.isNotEmpty) fc.write(';${fx.chain}');
    final lastLabel = fx.outLabel;

    final args = <String>['-y'];
    for (final path in inputIndex.keys) {
      if (imagePaths.contains(path)) {
        args.addAll(['-loop', '1', '-framerate', '30', '-i', path]);
      } else {
        args.add('-i');
        args.add(path);
      }
    }

    if (isGif) {
      fc.write(
        ';[$lastLabel]fps=15,scale=480:-1:flags=lanczos,split[g1][g2];'
        '[g1]palettegen[pal];[g2][pal]paletteuse[vout]',
      );
      args
        ..addAll(['-filter_complex', fc.toString()])
        ..addAll(['-map', '[vout]', '-loop', '0', outputPath]);
      return args;
    }

    final mbps = settings.bitrateMbps;
    args
      ..addAll(['-filter_complex', fc.toString()])
      ..addAll(['-map', '[$lastLabel]', '-map', '[aout]'])
      ..addAll([
        '-c:v', 'libx264',
        '-preset', 'veryfast',
        '-b:v', '${mbps}M',
        '-maxrate', '${(mbps * 1.5).round()}M',
        '-bufsize', '${mbps * 2}M',
        '-pix_fmt', 'yuv420p',
        '-c:a', 'aac',
        '-b:a', '128k',
        '-movflags', '+faststart',
        outputPath,
      ]);
    return args;
  }

  /// Chains one `split → trim → effect → overlay` stage per effect-layer clip.
  static ({String chain, String outLabel}) _effectChain(
    List<VideoClip> effects,
    ({int width, int height}) size,
    String inputLabel,
  ) {
    final parts = <String>[];
    var cur = inputLabel;
    var n = 0;
    final sorted = [...effects]
      ..sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
    for (final e in sorted) {
      final id = e.registryEffectId;
      final def = id == null ? null : EffectRegistry.byId(id);
      if (def == null || e.timelineMs <= 0) continue; // unknown id: skip
      final ctx = EffectContext(
        width: size.width,
        height: size.height,
        durationSeconds: e.timelineMs / 1000.0,
      );
      final out = 'fxo$n';
      parts.add(
        '[$cur]split=2[fxm$n][fxb$n];'
        '[fxb$n]trim=start=${_s(e.timelineStartMs)}:end=${_s(e.timelineEndMs)},setpts=PTS-STARTPTS,'
        '${def.filter(ctx)},scale=${size.width}:${size.height},setsar=1,format=yuv420p,'
        'setpts=PTS+${_s(e.timelineStartMs)}/TB[fxv$n];'
        '[fxm$n][fxv$n]overlay=eof_action=pass:repeatlast=0[$out]',
      );
      cur = out;
      n++;
    }
    return (chain: parts.join(';'), outLabel: cur);
  }

  static List<String> extractAudio(String path, String outputPath) =>
      ['-y', '-i', path, '-vn', '-c:a', 'aac', '-b:a', '192k', outputPath];

  static String _videoChain(
    VideoClip c,
    int input,
    int i,
    ({int width, int height}) size,
    ExportSettings settings,
  ) {
    final w = size.width;
    final h = size.height;
    final start = c.isImage ? 0.0 : c.inMs / 1000.0;
    final end = c.isImage ? (c.timelineMs / 1000.0) : (c.outMs / 1000.0);
    final g = c.colorGrade;
    final ck = c.chromaKey;
    final chromaHex = ck.hue >= 180 && ck.hue < 260
        ? '0x0000FF'
        : (ck.hue < 30 ? '0x000000' : '0x00FF00');
    final chromaFilter =
        'chromakey=$chromaHex:${ck.similarity.toStringAsFixed(3)}:${ck.blend.toStringAsFixed(3)}';
    final mask = c.mask;
    final tin = (c.transitionIn.durationMs > 0 ? c.transitionIn.durationMs : 500) / 1000.0;
    final tout = (c.transitionOut.durationMs > 0 ? c.transitionOut.durationMs : 500) / 1000.0;

    final f = <String>[
      'trim=start=${start.toStringAsFixed(3)}:end=${end.toStringAsFixed(3)}',
      'setpts=PTS-STARTPTS',
      if (!c.isImage && c.reversed) 'reverse',
      if (c.flipH) 'hflip',
      if (c.flipV) 'vflip',
      if (!c.isImage && c.speed != 1.0)
        'setpts=(PTS-STARTPTS)/${c.speed.toStringAsFixed(4)}',
      if (c.brightness != 0 || c.contrast != 1 || c.saturation != 1 || g.exposure != 0)
        'eq=brightness=${(c.brightness + g.exposure * 0.5).toStringAsFixed(3)}'
            ':contrast=${c.contrast.toStringAsFixed(3)}'
            ':saturation=${c.saturation.toStringAsFixed(3)}',
      ..._filterChain(c.filter),
      if (g.temperature != 0 || g.tint != 0)
        'colorbalance=rs=${(g.temperature * 0.15).toStringAsFixed(3)}'
            ':gs=${(-g.tint * 0.1).toStringAsFixed(3)}'
            ':bs=${(-g.temperature * 0.15).toStringAsFixed(3)}',
      if (ck.enabled) chromaFilter,
      if (c.effects.contains(ClipEffect.shake))
        'crop=iw*0.94:ih*0.94'
            ':(iw-ow)/2+(iw-ow)/2*sin(t*40)'
            ':(ih-oh)/2+(ih-oh)/2*cos(t*37)',
      'scale=$w:$h:force_original_aspect_ratio=decrease'
          '${settings.aiUhd ? ':flags=lanczos' : ''}',
      'pad=$w:$h:(ow-iw)/2:(oh-ih)/2:black',
      'setsar=1',
      if (settings.aiUhd) 'unsharp=5:5:0.8',
      if (c.effects.contains(ClipEffect.blur)) 'boxblur=8:1',
      if (c.effects.contains(ClipEffect.vignette) || g.vignette > 0)
        'vignette=PI/${(4 - g.vignette * 2).clamp(1.5, 4).toStringAsFixed(2)}',
      if (c.effects.contains(ClipEffect.grain)) 'noise=alls=20:allf=t',
      if (mask.enabled && mask.shape == MaskShape.rectangle)
        'crop=iw*${mask.width.toStringAsFixed(3)}:ih*${mask.height.toStringAsFixed(3)}'
            ':iw*${mask.centerX.toStringAsFixed(3)}-ow/2'
            ':ih*${mask.centerY.toStringAsFixed(3)}-oh/2,'
            'pad=$w:$h:(ow-iw)/2:(oh-ih)/2:black',
      if (c.opacity < 1.0)
        'lutrgb=r=val*${c.opacity.toStringAsFixed(3)}'
            ':g=val*${c.opacity.toStringAsFixed(3)}'
            ':b=val*${c.opacity.toStringAsFixed(3)}',
      if (c.effects.contains(ClipEffect.fadeIn) || c.transitionIn.type != TransitionType.none)
        'fade=t=in:st=0:d=${tin.toStringAsFixed(3)}',
      if (c.effects.contains(ClipEffect.fadeOut) || c.transitionOut.type != TransitionType.none)
        'fade=t=out:st=${_fadeOutStart(c)}:d=${tout.toStringAsFixed(3)}',
      if (settings.opticalFlow)
        'minterpolate=fps=${settings.fps}:mi_mode=mci:mc_mode=aobmc:vsbmc=1'
      else
        'fps=${settings.fps}',
      'format=yuv420p',
    ];
    final stream = c.isImage ? '[$input:0]' : '[$input:v]';
    return '$stream${f.join(',')}[v$i]';
  }

  static List<String> _filterChain(ClipFilter filter) => switch (filter) {
        ClipFilter.none => const [],
        ClipFilter.warm => const ['colorbalance=rs=0.12:rm=0.10:bs=-0.12:bm=-0.10'],
        ClipFilter.cool => const ['colorbalance=rs=-0.12:rm=-0.10:bs=0.12:bm=0.10'],
        ClipFilter.mono => const ['hue=s=0'],
        ClipFilter.vivid => const ['eq=saturation=1.4:contrast=1.1'],
        ClipFilter.fade => const ['eq=contrast=0.85:brightness=0.05:saturation=0.8'],
      };

  static String _audioChain(VideoClip c, int input, int i) {
    if (!c.hasAudio) {
      return 'anullsrc=r=44100:cl=stereo,'
          'atrim=duration=${_s(c.timelineMs)},asetpts=PTS-STARTPTS[a$i]';
    }
    final durS = c.timelineMs / 1000.0;
    final fi = (c.audioFadeInMs / 1000.0).clamp(0.0, durS);
    final fo = (c.audioFadeOutMs / 1000.0).clamp(0.0, durS);
    final f = <String>[
      'atrim=start=${_s(c.inMs)}:end=${_s(c.outMs)}',
      'asetpts=PTS-STARTPTS',
      if (c.reversed) 'areverse',
      if (c.speed != 1.0) atempoChain(c.speed),
      if (c.denoise) 'highpass=f=200,lowpass=f=3000',
      'volume=${c.volume.toStringAsFixed(3)}',
      if (fi > 0) 'afade=t=in:st=0:d=${fi.toStringAsFixed(3)}',
      if (fo > 0)
        'afade=t=out:st=${(durS - fo).clamp(0.0, durS).toStringAsFixed(3)}:d=${fo.toStringAsFixed(3)}',
      'aresample=44100',
      'aformat=sample_fmts=fltp:channel_layouts=stereo',
    ];
    return '[$input:a]${f.join(',')}[a$i]';
  }

  static String _fadeOutStart(VideoClip c) {
    final start = (c.timelineMs / 1000.0 - 0.5).clamp(0.0, double.infinity);
    return start.toStringAsFixed(3);
  }

  static String _s(int ms) => (ms / 1000.0).toStringAsFixed(3);

  static int _even(int v) => v.isEven ? v : v + 1;
}
