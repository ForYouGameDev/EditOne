import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

// Video effects, defined in ONE place.
//
// To add a new effect, add one [EffectDef] to [EffectRegistry.all] below:
//   * `filter`  - the FFmpeg filter used when exporting (required).
//   * `preview` - how to fake it live in the editor preview (optional; leave it
//                 out and the effect is only visible in the exported video).
// It then shows up in the Effects sheet (under its category), on the effects
// layer of the timeline and in the exported video. No other file needs changes.
//
// FFmpeg filter reference: https://ffmpeg.org/ffmpeg-filters.html

/// Info an effect can use when it builds its FFmpeg filter.
class EffectContext {
  const EffectContext({required this.width, required this.height, required this.durationSeconds});

  /// Output frame size.
  final int width;
  final int height;

  /// How long this effect lasts on the timeline.
  final double durationSeconds;
}

/// Info an effect can use when it draws its live preview.
class EffectPreviewContext {
  const EffectPreviewContext({required this.localSeconds, required this.durationSeconds});

  /// Seconds since this effect started.
  final double localSeconds;
  final double durationSeconds;
}

class EffectDef {
  const EffectDef({
    required this.id,
    required this.label,
    required this.category,
    required this.filter,
    this.preview,
  });

  /// Stable id (stored in projects). Never rename an id once shipped.
  final String id;
  final String label;

  /// Tab in the Effects sheet.
  final String category;

  /// FFmpeg filter(s) for this effect, comma separated. The frame size must stay
  /// the same, or be scaled back to [EffectContext.width] x [EffectContext.height].
  final String Function(EffectContext ctx) filter;

  /// Optional live preview: wraps the video frame.
  final Widget Function(Widget child, EffectPreviewContext ctx)? preview;
}

class EffectRegistry {
  const EffectRegistry._();

  static final List<EffectDef> all = [
    // ------------------------------------------------------------- Trending
    EffectDef(
      id: 'shake',
      label: 'Shake',
      category: 'Trending',
      filter: (c) => 'crop=iw*0.94:ih*0.94'
          ':(iw-ow)/2+(iw-ow)/2*sin(t*40)'
          ':(ih-oh)/2+(ih-oh)/2*cos(t*37),'
          'scale=${c.width}:${c.height}',
      preview: (child, c) => Transform.translate(
        offset: Offset(math.sin(c.localSeconds * 40) * 6, math.cos(c.localSeconds * 37) * 6),
        child: child,
      ),
    ),
    EffectDef(
      id: 'blur',
      label: 'Blur',
      category: 'Trending',
      filter: (_) => 'boxblur=10:2',
      preview: (child, _) => ImageFiltered(
        imageFilter: ui.ImageFilter.blur(sigmaX: 6, sigmaY: 6),
        child: child,
      ),
    ),
    EffectDef(
      id: 'flash',
      label: 'Flash',
      category: 'Trending',
      filter: (_) => "eq=brightness='0.8*max(0,1-t*3)':eval=frame",
      preview: (child, c) {
        final a = (0.8 * math.max(0.0, 1 - c.localSeconds * 3)).clamp(0.0, 1.0).toDouble();
        return Stack(
          fit: StackFit.expand,
          children: [
            child,
            IgnorePointer(child: ColoredBox(color: Colors.white.withValues(alpha: a))),
          ],
        );
      },
    ),
    EffectDef(
      id: 'rgb_split',
      label: 'RGB Split',
      category: 'Trending',
      filter: (_) => 'rgbashift=rh=-10:bh=10',
    ),
    EffectDef(
      id: 'glitch',
      label: 'Glitch',
      category: 'Trending',
      filter: (_) => 'rgbashift=rh=-14:bh=14:gv=6,noise=alls=25:allf=t',
    ),
    EffectDef(
      id: 'fade_in',
      label: 'Fade In',
      category: 'Trending',
      filter: (_) => 'fade=t=in:st=0:d=0.5',
      preview: (child, c) => ColoredBox(
        color: Colors.black,
        child: Opacity(opacity: (c.localSeconds / 0.5).clamp(0.0, 1.0).toDouble(), child: child),
      ),
    ),
    EffectDef(
      id: 'fade_out',
      label: 'Fade Out',
      category: 'Trending',
      filter: (c) {
        final start = math.max(0.0, c.durationSeconds - 0.5);
        return 'fade=t=out:st=${start.toStringAsFixed(3)}:d=0.5';
      },
      preview: (child, c) => ColoredBox(
        color: Colors.black,
        child: Opacity(
          opacity: ((c.durationSeconds - c.localSeconds) / 0.5).clamp(0.0, 1.0).toDouble(),
          child: child,
        ),
      ),
    ),
    // -------------------------------------------------------------- Classic
    EffectDef(
      id: 'vignette',
      label: 'Vignette',
      category: 'Classic',
      filter: (_) => 'vignette=PI/4',
      preview: (child, _) => Stack(
        fit: StackFit.expand,
        children: [
          child,
          const IgnorePointer(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  radius: 0.9,
                  colors: [Colors.transparent, Colors.black87],
                  stops: [0.55, 1.0],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    EffectDef(
      id: 'grain',
      label: 'Grainy Crackle',
      category: 'Classic',
      filter: (_) => 'noise=alls=20:allf=t',
    ),
    EffectDef(
      id: 'mirror',
      label: 'Mirror',
      category: 'Classic',
      filter: (_) => 'hflip',
      preview: (child, _) => Transform.flip(flipX: true, child: child),
    ),
    EffectDef(
      id: 'negative',
      label: 'Negative',
      category: 'Classic',
      filter: (_) => 'negate',
      preview: (child, _) => ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          -1, 0, 0, 0, 255, //
          0, -1, 0, 0, 255,
          0, 0, -1, 0, 255,
          0, 0, 0, 1, 0,
        ]),
        child: child,
      ),
    ),
    EffectDef(
      id: 'bw',
      label: 'Black & White',
      category: 'Classic',
      filter: (_) => 'hue=s=0',
      preview: (child, _) => ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0,
          0.2126, 0.7152, 0.0722, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: child,
      ),
    ),
    EffectDef(
      id: 'sepia',
      label: 'Sepia',
      category: 'Classic',
      filter: (_) => 'colorchannelmixer=.393:.769:.189:0:.349:.686:.168:0:.272:.534:.131',
      preview: (child, _) => ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.393, 0.769, 0.189, 0, 0, //
          0.349, 0.686, 0.168, 0, 0,
          0.272, 0.534, 0.131, 0, 0,
          0, 0, 0, 1, 0,
        ]),
        child: child,
      ),
    ),
    EffectDef(
      id: 'pixelate',
      label: 'Pixelate',
      category: 'Classic',
      filter: (c) => 'scale=iw/20:ih/20,scale=${c.width}:${c.height}:flags=neighbor',
    ),
    EffectDef(
      id: 'sharpen',
      label: 'Sharpen',
      category: 'Classic',
      filter: (_) => 'unsharp=5:5:1.5',
    ),
  ];

  static EffectDef? byId(String id) {
    for (final e in all) {
      if (e.id == id) return e;
    }
    return null;
  }

  /// Categories in display order (order of first appearance in [all]).
  static List<String> get categories {
    final seen = <String>[];
    for (final e in all) {
      if (!seen.contains(e.category)) seen.add(e.category);
    }
    return seen;
  }

  static List<EffectDef> inCategory(String category) {
    return [
      for (final e in all)
        if (e.category == category) e,
    ];
  }
}
