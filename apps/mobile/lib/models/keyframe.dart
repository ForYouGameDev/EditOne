import 'package:flutter/foundation.dart';

/// How a keyframe value is interpolated toward the next keyframe.
enum Interpolation { hold, linear, easeIn, easeOut, easeInOut }

extension InterpolationInfo on Interpolation {
  String get label => switch (this) {
        Interpolation.hold => 'Hold',
        Interpolation.linear => 'Linear',
        Interpolation.easeIn => 'Ease In',
        Interpolation.easeOut => 'Ease Out',
        Interpolation.easeInOut => 'Ease In-Out',
      };
}

/// Animatable properties that can hold keyframes.
enum KeyProp {
  opacity,
  scale,
  positionX,
  positionY,
  rotation,
  volume,
  brightness,
  contrast,
  saturation,
}

extension KeyPropInfo on KeyProp {
  String get label => switch (this) {
        KeyProp.opacity => 'Opacity',
        KeyProp.scale => 'Scale',
        KeyProp.positionX => 'Position X',
        KeyProp.positionY => 'Position Y',
        KeyProp.rotation => 'Rotation',
        KeyProp.volume => 'Volume',
        KeyProp.brightness => 'Brightness',
        KeyProp.contrast => 'Contrast',
        KeyProp.saturation => 'Saturation',
      };

  double get defaultValue => switch (this) {
        KeyProp.opacity => 1.0,
        KeyProp.scale => 1.0,
        KeyProp.positionX => 0.0,
        KeyProp.positionY => 0.0,
        KeyProp.rotation => 0.0,
        KeyProp.volume => 1.0,
        KeyProp.brightness => 0.0,
        KeyProp.contrast => 1.0,
        KeyProp.saturation => 1.0,
      };

  double get min => switch (this) {
        KeyProp.opacity => 0.0,
        KeyProp.scale => 0.1,
        KeyProp.positionX => -2.0,
        KeyProp.positionY => -2.0,
        KeyProp.rotation => -360.0,
        KeyProp.volume => 0.0,
        KeyProp.brightness => -1.0,
        KeyProp.contrast => 0.0,
        KeyProp.saturation => 0.0,
      };

  double get max => switch (this) {
        KeyProp.opacity => 1.0,
        KeyProp.scale => 4.0,
        KeyProp.positionX => 2.0,
        KeyProp.positionY => 2.0,
        KeyProp.rotation => 360.0,
        KeyProp.volume => 2.0,
        KeyProp.brightness => 1.0,
        KeyProp.contrast => 2.0,
        KeyProp.saturation => 3.0,
      };
}

/// One keyframe on a property curve. Time is relative to the clip's timeline start (ms).
@immutable
class Keyframe {
  const Keyframe({
    required this.id,
    required this.timeMs,
    required this.value,
    this.interpolation = Interpolation.linear,
  });

  final String id;
  final int timeMs;
  final double value;
  final Interpolation interpolation;

  Keyframe copyWith({
    int? timeMs,
    double? value,
    Interpolation? interpolation,
  }) {
    return Keyframe(
      id: id,
      timeMs: timeMs ?? this.timeMs,
      value: value ?? this.value,
      interpolation: interpolation ?? this.interpolation,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'timeMs': timeMs,
        'value': value,
        'interpolation': interpolation.name,
      };

  static Keyframe fromJson(Map<String, dynamic> j) => Keyframe(
        id: j['id'] as String,
        timeMs: j['timeMs'] as int,
        value: (j['value'] as num).toDouble(),
        interpolation: Interpolation.values.firstWhere(
          (e) => e.name == j['interpolation'],
          orElse: () => Interpolation.linear,
        ),
      );
}

/// All keyframes for one property on a clip, sorted by time.
@immutable
class KeyframeTrack {
  const KeyframeTrack({
    required this.property,
    this.keyframes = const [],
  });

  final KeyProp property;
  final List<Keyframe> keyframes;

  KeyframeTrack copyWith({List<Keyframe>? keyframes}) =>
      KeyframeTrack(property: property, keyframes: keyframes ?? this.keyframes);

  /// Evaluate the property value at [localMs] (relative to clip start on timeline).
  double valueAt(int localMs, {double? fallback}) {
    final fb = fallback ?? property.defaultValue;
    if (keyframes.isEmpty) return fb;

    final sorted = [...keyframes]..sort((a, b) => a.timeMs.compareTo(b.timeMs));
    if (localMs <= sorted.first.timeMs) return sorted.first.value;
    if (localMs >= sorted.last.timeMs) return sorted.last.value;

    for (var i = 0; i < sorted.length - 1; i++) {
      final a = sorted[i];
      final b = sorted[i + 1];
      if (localMs >= a.timeMs && localMs <= b.timeMs) {
        final span = (b.timeMs - a.timeMs).toDouble();
        if (span <= 0) return b.value;
        final t = (localMs - a.timeMs) / span;
        return _interp(a.value, b.value, t, a.interpolation);
      }
    }
    return sorted.last.value;
  }

  static double _interp(double a, double b, double t, Interpolation mode) {
    final eased = switch (mode) {
      Interpolation.hold => 0.0,
      Interpolation.linear => t,
      Interpolation.easeIn => t * t,
      Interpolation.easeOut => 1 - (1 - t) * (1 - t),
      Interpolation.easeInOut => t < 0.5 ? 2 * t * t : 1 - ((-2 * t + 2) * (-2 * t + 2)) / 2,
    };
    return a + (b - a) * eased;
  }

  Map<String, dynamic> toJson() => {
        'property': property.name,
        'keyframes': keyframes.map((k) => k.toJson()).toList(),
      };

  static KeyframeTrack fromJson(Map<String, dynamic> j) => KeyframeTrack(
        property: KeyProp.values.firstWhere(
          (e) => e.name == j['property'],
          orElse: () => KeyProp.opacity,
        ),
        keyframes: [
          for (final k in (j['keyframes'] as List? ?? const []))
            Keyframe.fromJson(Map<String, dynamic>.from(k as Map)),
        ],
      );
}
