import 'package:flutter/foundation.dart';

/// A visual effect applied to a whole clip (v1: per-clip, not per time range).
enum ClipEffect { fadeIn, fadeOut, blur, vignette, shake, grain }

extension ClipEffectInfo on ClipEffect {
  String get label => switch (this) {
        ClipEffect.fadeIn => 'Fade In',
        ClipEffect.fadeOut => 'Fade Out',
        ClipEffect.blur => 'Blur',
        ClipEffect.vignette => 'Vignette',
        ClipEffect.shake => 'Shake',
        ClipEffect.grain => 'Grainy Crackle',
      };
}

/// Colour filters (simple eq/curves based, no LUT files needed).
enum ClipFilter { none, warm, cool, mono, vivid, fade }

extension ClipFilterInfo on ClipFilter {
  String get label => switch (this) {
        ClipFilter.none => 'None',
        ClipFilter.warm => 'Warm',
        ClipFilter.cool => 'Cool',
        ClipFilter.mono => 'Mono',
        ClipFilter.vivid => 'Vivid',
        ClipFilter.fade => 'Fade',
      };
}

/// One clip on the main track. Immutable; use [copyWith].
@immutable
class VideoClip {
  const VideoClip({
    required this.id,
    required this.path,
    required this.sourceDurationMs,
    this.hasAudio = true,
    this.isImage = false,
    this.inMs = 0,
    int? outMs,
    this.speed = 1.0,
    this.volume = 1.0,
    this.reversed = false,
    this.opacity = 1.0,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.saturation = 1.0,
    this.filter = ClipFilter.none,
    this.effects = const [],
  }) : outMs = outMs ?? sourceDurationMs;

  final String id;
  final String path;
  final int sourceDurationMs;
  final bool hasAudio;

  /// True when the source is a still image (photo). Treated as a fixed-duration
  /// clip on the timeline; preview shows the image instead of a video player.
  final bool isImage;

  /// Trim range inside the source file.
  final int inMs;
  final int outMs;

  final double speed; // 0.1 .. 100
  final double volume; // 0 .. 2 (0 = muted)
  final bool reversed;
  final double opacity; // 0 .. 1
  final double brightness; // -1 .. 1
  final double contrast; // 0 .. 2
  final double saturation; // 0 .. 3
  final ClipFilter filter;
  final List<ClipEffect> effects;

  int get trimmedMs => outMs - inMs;

  /// Length on the timeline after speed is applied.
  int get timelineMs => (trimmedMs / speed).round();

  VideoClip copyWith({
    String? id,
    int? inMs,
    int? outMs,
    double? speed,
    double? volume,
    bool? reversed,
    double? opacity,
    double? brightness,
    double? contrast,
    double? saturation,
    ClipFilter? filter,
    List<ClipEffect>? effects,
  }) {
    return VideoClip(
      id: id ?? this.id,
      path: path,
      sourceDurationMs: sourceDurationMs,
      hasAudio: hasAudio,
      isImage: isImage,
      inMs: inMs ?? this.inMs,
      outMs: outMs ?? this.outMs,
      speed: speed ?? this.speed,
      volume: volume ?? this.volume,
      reversed: reversed ?? this.reversed,
      opacity: opacity ?? this.opacity,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      filter: filter ?? this.filter,
      effects: effects ?? this.effects,
    );
  }
}
