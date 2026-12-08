import '../models/aspect.dart';
import '../models/clip.dart';
import '../models/export_settings.dart';

/// Pure-Dart builder for the FFmpeg arguments used to render a project.
///
/// No Flutter or FFmpeg import here on purpose, so it can be unit tested on any
/// machine. The argument list is passed to FFmpegKit.executeWithArguments, so no
/// shell quoting is needed for file paths.
class FfmpegCommand {
  const FfmpegCommand._();

  /// Output frame size for an aspect option and resolution. Always even numbers
  /// (H.264 requires it).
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

  /// atempo only accepts 0.5..2.0 in older FFmpeg builds, so chain filters.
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

  /// Builds the full argument list for rendering [clips] to [outputPath].
  static List<String> export({
    required List<VideoClip> clips,
    required ExportSettings settings,
    required AspectOption aspect,
    required String outputPath,
    double originalRatio = 16 / 9,
  }) {
    if (clips.isEmpty) {
      throw ArgumentError('Nothing to export: the timeline has no clips.');
    }

    final size = canvasSize(
      aspect: aspect,
      resolution: settings.resolution,
      originalRatio: originalRatio,
    );
    final isGif = settings.kind == ExportKind.gif;

    // One -i per distinct source file. Images get -loop 1 so they can last
    // for the clip duration.
    final inputIndex = <String, int>{};
    final imagePaths = <String>{};
    for (final c in clips) {
      inputIndex.putIfAbsent(c.path, () => inputIndex.length);
      if (c.isImage) imagePaths.add(c.path);
    }

    final fc = StringBuffer();
    for (var i = 0; i < clips.length; i++) {
      final c = clips[i];
      final idx = inputIndex[c.path]!;
      fc.write(_videoChain(c, idx, i, size, settings));
      fc.write(';');
      if (!isGif) {
        fc.write(_audioChain(c, idx, i));
        fc.write(';');
      }
    }

    for (var i = 0; i < clips.length; i++) {
      fc.write('[v$i]');
      if (!isGif) fc.write('[a$i]');
    }
    fc.write(
      'concat=n=${clips.length}:v=1:a=${isGif ? 0 : 1}'
      '${isGif ? '[vcat]' : '[vout][aout]'}',
    );

    final args = <String>['-y'];
    for (final path in inputIndex.keys) {
      if (imagePaths.contains(path)) {
        // Loop the still image so trim/duration filters work.
        args.addAll(['-loop', '1', '-framerate', '30', '-i', path]);
      } else {
        args.add('-i');
        args.add(path);
      }
    }

    if (isGif) {
      fc.write(
        ';[vcat]fps=15,scale=480:-1:flags=lanczos,split[g1][g2];'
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
      ..addAll(['-map', '[vout]', '-map', '[aout]'])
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

  /// Extracts the audio of [path] to an .m4a file.
  static List<String> extractAudio(String path, String outputPath) =>
      ['-y', '-i', path, '-vn', '-c:a', 'aac', '-b:a', '192k', outputPath];

  // ---------------------------------------------------------------- video

  static String _videoChain(
    VideoClip c,
    int input,
    int i,
    ({int width, int height}) size,
    ExportSettings settings,
  ) {
    final w = size.width;
    final h = size.height;
    // For still images the artificial duration is used; for video the real trim.
    final start = c.isImage ? 0.0 : c.inMs / 1000.0;
    final end = c.isImage ? (c.timelineMs / 1000.0) : (c.outMs / 1000.0);
    final f = <String>[
      'trim=start=${start.toStringAsFixed(3)}:end=${end.toStringAsFixed(3)}',
      'setpts=PTS-STARTPTS',
      if (!c.isImage && c.reversed) 'reverse',
      if (!c.isImage && c.speed != 1.0)
        'setpts=(PTS-STARTPTS)/${c.speed.toStringAsFixed(4)}',
      if (c.brightness != 0 || c.contrast != 1 || c.saturation != 1)
        'eq=brightness=${c.brightness.toStringAsFixed(3)}'
            ':contrast=${c.contrast.toStringAsFixed(3)}'
            ':saturation=${c.saturation.toStringAsFixed(3)}',
      ..._filterChain(c.filter),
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
      if (c.effects.contains(ClipEffect.vignette)) 'vignette=PI/4',
      if (c.effects.contains(ClipEffect.grain)) 'noise=alls=20:allf=t',
      if (c.opacity < 1.0)
        'lutrgb=r=val*${c.opacity.toStringAsFixed(3)}'
            ':g=val*${c.opacity.toStringAsFixed(3)}'
            ':b=val*${c.opacity.toStringAsFixed(3)}',
      if (c.effects.contains(ClipEffect.fadeIn)) 'fade=t=in:st=0:d=0.5',
      if (c.effects.contains(ClipEffect.fadeOut))
        'fade=t=out:st=${_fadeOutStart(c)}:d=0.5',
      if (settings.opticalFlow)
        'minterpolate=fps=${settings.fps}:mi_mode=mci:mc_mode=aobmc:vsbmc=1'
      else
        'fps=${settings.fps}',
      'format=yuv420p',
    ];
    // Images may not have a video stream label that FFmpeg always accepts as :v;
    // using the stream index 0 is safer for stills.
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

  // ---------------------------------------------------------------- audio

  static String _audioChain(VideoClip c, int input, int i) {
    if (!c.hasAudio) {
      return 'anullsrc=r=44100:cl=stereo,'
          'atrim=duration=${_s(c.timelineMs)},asetpts=PTS-STARTPTS[a$i]';
    }
    final f = <String>[
      'atrim=start=${_s(c.inMs)}:end=${_s(c.outMs)}',
      'asetpts=PTS-STARTPTS',
      if (c.reversed) 'areverse',
      if (c.speed != 1.0) atempoChain(c.speed),
      'volume=${c.volume.toStringAsFixed(3)}',
      'aresample=44100',
      'aformat=sample_fmts=fltp:channel_layouts=stereo',
    ];
    return '[$input:a]${f.join(',')}[a$i]';
  }

  // -------------------------------------------------------------- helpers

  static String _fadeOutStart(VideoClip c) {
    final start = (c.timelineMs / 1000.0 - 0.5).clamp(0.0, double.infinity);
    return start.toStringAsFixed(3);
  }

  static String _s(int ms) => (ms / 1000.0).toStringAsFixed(3);

  static int _even(int v) => v.isEven ? v : v + 1;
}
