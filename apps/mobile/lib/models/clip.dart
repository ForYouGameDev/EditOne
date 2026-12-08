import 'package:flutter/foundation.dart';

import 'keyframe.dart';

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

/// One clip on any track. Immutable; use [copyWith].
@immutable
class TimelineClip {
  const TimelineClip({
    required this.id,
    required this.path,
    required this.sourceDurationMs,
    this.assetId,
    this.trackId,
    this.timelineStartMs = 0,
    this.hasAudio = true,
    this.isImage = false,
    this.isEffect = false,
    this.inMs = 0,
    int? outMs,
    this.speed = 1.0,
    this.volume = 1.0,
    this.reversed = false,
    this.opacity = 1.0,
    this.scale = 1.0,
    this.positionX = 0.0,
    this.positionY = 0.0,
    this.rotation = 0.0,
    this.brightness = 0.0,
    this.contrast = 1.0,
    this.saturation = 1.0,
    this.filter = ClipFilter.none,
    this.effects = const [],
    this.keyframeTracks = const [],
  }) : outMs = outMs ?? sourceDurationMs;

  final String id;
  final String path;
  final String? assetId;
  final String? trackId;
  final int sourceDurationMs;
  final bool hasAudio;
  final bool isImage;
  final bool isEffect;
  final int timelineStartMs;
  final int inMs;
  final int outMs;
  final double speed;
  final double volume;
  final bool reversed;
  final double opacity;
  final double scale;
  final double positionX;
  final double positionY;
  final double rotation;
  final double brightness;
  final double contrast;
  final double saturation;
  final ClipFilter filter;
  final List<ClipEffect> effects;
  final List<KeyframeTrack> keyframeTracks;

  int get trimmedMs => outMs - inMs;
  int get timelineMs => (trimmedMs / speed).round().clamp(1, 1 << 30);
  int get timelineEndMs => timelineStartMs + timelineMs;

  double baseValue(KeyProp p) => switch (p) {
        KeyProp.opacity => opacity,
        KeyProp.scale => scale,
        KeyProp.positionX => positionX,
        KeyProp.positionY => positionY,
        KeyProp.rotation => rotation,
        KeyProp.volume => volume,
        KeyProp.brightness => brightness,
        KeyProp.contrast => contrast,
        KeyProp.saturation => saturation,
      };

  double valueAt(KeyProp prop, int localMs) {
    for (final t in keyframeTracks) {
      if (t.property == prop && t.keyframes.isNotEmpty) {
        return t.valueAt(localMs, fallback: baseValue(prop));
      }
    }
    return baseValue(prop);
  }

  KeyframeTrack? trackFor(KeyProp prop) {
    for (final t in keyframeTracks) {
      if (t.property == prop) return t;
    }
    return null;
  }

  TimelineClip copyWith({
    String? id,
    String? trackId,
    int? timelineStartMs,
    int? inMs,
    int? outMs,
    double? speed,
    double? volume,
    bool? reversed,
    double? opacity,
    double? scale,
    double? positionX,
    double? positionY,
    double? rotation,
    double? brightness,
    double? contrast,
    double? saturation,
    ClipFilter? filter,
    List<ClipEffect>? effects,
    List<KeyframeTrack>? keyframeTracks,
  }) {
    return TimelineClip(
      id: id ?? this.id,
      path: path,
      assetId: assetId,
      trackId: trackId ?? this.trackId,
      sourceDurationMs: sourceDurationMs,
      hasAudio: hasAudio,
      isImage: isImage,
      isEffect: isEffect,
      timelineStartMs: timelineStartMs ?? this.timelineStartMs,
      inMs: inMs ?? this.inMs,
      outMs: outMs ?? this.outMs,
      speed: speed ?? this.speed,
      volume: volume ?? this.volume,
      reversed: reversed ?? this.reversed,
      opacity: opacity ?? this.opacity,
      scale: scale ?? this.scale,
      positionX: positionX ?? this.positionX,
      positionY: positionY ?? this.positionY,
      rotation: rotation ?? this.rotation,
      brightness: brightness ?? this.brightness,
      contrast: contrast ?? this.contrast,
      saturation: saturation ?? this.saturation,
      filter: filter ?? this.filter,
      effects: effects ?? this.effects,
      keyframeTracks: keyframeTracks ?? this.keyframeTracks,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'path': path,
        'assetId': assetId,
        'trackId': trackId,
        'sourceDurationMs': sourceDurationMs,
        'hasAudio': hasAudio,
        'isImage': isImage,
        'isEffect': isEffect,
        'timelineStartMs': timelineStartMs,
        'inMs': inMs,
        'outMs': outMs,
        'speed': speed,
        'volume': volume,
        'reversed': reversed,
        'opacity': opacity,
        'scale': scale,
        'positionX': positionX,
        'positionY': positionY,
        'rotation': rotation,
        'brightness': brightness,
        'contrast': contrast,
        'saturation': saturation,
        'filter': filter.name,
        'effects': effects.map((e) => e.name).toList(),
        'keyframeTracks': keyframeTracks.map((t) => t.toJson()).toList(),
      };

  static TimelineClip fromJson(Map<String, dynamic> j) => TimelineClip(
        id: j['id'] as String,
        path: j['path'] as String,
        assetId: j['assetId'] as String?,
        trackId: j['trackId'] as String?,
        sourceDurationMs: j['sourceDurationMs'] as int? ?? 0,
        hasAudio: j['hasAudio'] as bool? ?? true,
        isImage: j['isImage'] as bool? ?? false,
        isEffect: j['isEffect'] as bool? ?? false,
        timelineStartMs: j['timelineStartMs'] as int? ?? 0,
        inMs: j['inMs'] as int? ?? 0,
        outMs: j['outMs'] as int?,
        speed: (j['speed'] as num?)?.toDouble() ?? 1.0,
        volume: (j['volume'] as num?)?.toDouble() ?? 1.0,
        reversed: j['reversed'] as bool? ?? false,
        opacity: (j['opacity'] as num?)?.toDouble() ?? 1.0,
        scale: (j['scale'] as num?)?.toDouble() ?? 1.0,
        positionX: (j['positionX'] as num?)?.toDouble() ?? 0.0,
        positionY: (j['positionY'] as num?)?.toDouble() ?? 0.0,
        rotation: (j['rotation'] as num?)?.toDouble() ?? 0.0,
        brightness: (j['brightness'] as num?)?.toDouble() ?? 0.0,
        contrast: (j['contrast'] as num?)?.toDouble() ?? 1.0,
        saturation: (j['saturation'] as num?)?.toDouble() ?? 1.0,
        filter: ClipFilter.values.firstWhere(
          (e) => e.name == j['filter'],
          orElse: () => ClipFilter.none,
        ),
        effects: [
          for (final name in (j['effects'] as List? ?? const []))
            ClipEffect.values.firstWhere(
              (e) => e.name == name,
              orElse: () => ClipEffect.fadeIn,
            ),
        ],
        keyframeTracks: [
          for (final t in (j['keyframeTracks'] as List? ?? const []))
            KeyframeTrack.fromJson(Map<String, dynamic>.from(t as Map)),
        ],
      );
}

/// Back-compat alias used by older call sites / export path.
typedef VideoClip = TimelineClip;
