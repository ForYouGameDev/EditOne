import 'dart:math' as math;

import 'package:flutter/foundation.dart';

/// How a keyframe value is interpolated toward the next keyframe.
/// Presets + freeform cubic-bezier for fully custom graphs.
enum Interpolation {
  hold,
  linear,
  easeIn,
  easeOut,
  easeInOut,
  easeInCubic,
  easeOutCubic,
  easeInOutCubic,
  easeInBack,
  easeOutBack,
  easeInOutBack,
  bounce,
  elastic,
  custom, // uses bezier (x1,y1,x2,y2) on the keyframe
}

extension InterpolationInfo on Interpolation {
  String get label => switch (this) {
        Interpolation.hold => 'Hold',
        Interpolation.linear => 'Linear',
        Interpolation.easeIn => 'Ease In',
        Interpolation.easeOut => 'Ease Out',
        Interpolation.easeInOut => 'Ease In-Out',
        Interpolation.easeInCubic => 'Ease In Cubic',
        Interpolation.easeOutCubic => 'Ease Out Cubic',
        Interpolation.easeInOutCubic => 'Ease In-Out Cubic',
        Interpolation.easeInBack => 'Ease In Back',
        Interpolation.easeOutBack => 'Ease Out Back',
        Interpolation.easeInOutBack => 'Ease In-Out Back',
        Interpolation.bounce => 'Bounce',
        Interpolation.elastic => 'Elastic',
        Interpolation.custom => 'Custom',
      };

  String get shortLabel => switch (this) {
        Interpolation.hold => 'Hold',
        Interpolation.linear => 'Lin',
        Interpolation.easeIn => 'In',
        Interpolation.easeOut => 'Out',
        Interpolation.easeInOut => 'InOut',
        Interpolation.easeInCubic => 'In³',
        Interpolation.easeOutCubic => 'Out³',
        Interpolation.easeInOutCubic => 'InOut³',
        Interpolation.easeInBack => 'BackIn',
        Interpolation.easeOutBack => 'BackOut',
        Interpolation.easeInOutBack => 'Back',
        Interpolation.bounce => 'Bounce',
        Interpolation.elastic => 'Elastic',
        Interpolation.custom => 'Custom',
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
/// For [Interpolation.custom], [bx1],[by1],[bx2],[by2] are cubic-bezier control points (0–1).
@immutable
class Keyframe {
  const Keyframe({
    required this.id,
    required this.timeMs,
    required this.value,
    this.interpolation = Interpolation.linear,
    this.bx1 = 0.42,
    this.by1 = 0.0,
    this.bx2 = 0.58,
    this.by2 = 1.0,
  });

  final String id;
  final int timeMs;
  final double value;
  final Interpolation interpolation;

  /// Cubic-bezier control points for [Interpolation.custom] (CSS-style).
  final double bx1;
  final double by1;
  final double bx2;
  final double by2;

  Keyframe copyWith({
    int? timeMs,
    double? value,
    Interpolation? interpolation,
    double? bx1,
    double? by1,
    double? bx2,
    double? by2,
  }) {
    return Keyframe(
      id: id,
      timeMs: timeMs ?? this.timeMs,
      value: value ?? this.value,
      interpolation: interpolation ?? this.interpolation,
      bx1: bx1 ?? this.bx1,
      by1: by1 ?? this.by1,
      bx2: bx2 ?? this.bx2,
      by2: by2 ?? this.by2,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'timeMs': timeMs,
        'value': value,
        'interpolation': interpolation.name,
        'bx1': bx1,
        'by1': by1,
        'bx2': bx2,
        'by2': by2,
      };

  static Keyframe fromJson(Map<String, dynamic> j) => Keyframe(
        id: j['id'] as String,
        timeMs: j['timeMs'] as int,
        value: (j['value'] as num).toDouble(),
        interpolation: Interpolation.values.firstWhere(
          (e) => e.name == j['interpolation'],
          orElse: () => Interpolation.linear,
        ),
        bx1: (j['bx1'] as num?)?.toDouble() ?? 0.42,
        by1: (j['by1'] as num?)?.toDouble() ?? 0.0,
        bx2: (j['bx2'] as num?)?.toDouble() ?? 0.58,
        by2: (j['by2'] as num?)?.toDouble() ?? 1.0,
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
        return _interp(a, b.value, t);
      }
    }
    return sorted.last.value;
  }

  static double _interp(Keyframe a, double bVal, double t) {
    final eased = _ease(t, a);
    return a.value + (bVal - a.value) * eased;
  }

  /// Public sample of the easing curve at t in [0,1] (for graph drawing).
  static double easeFor(double t, Keyframe kf) => _ease(t, kf);

  static double _ease(double t, Keyframe kf) {
    const c1 = 1.70158;
    const c2 = c1 * 1.525;
    const c3 = c1 + 1;
    switch (kf.interpolation) {
      case Interpolation.hold:
        return 0.0;
      case Interpolation.linear:
        return t;
      case Interpolation.easeIn:
        return t * t;
      case Interpolation.easeOut:
        return 1 - (1 - t) * (1 - t);
      case Interpolation.easeInOut:
        return t < 0.5 ? 2 * t * t : 1 - ((-2 * t + 2) * (-2 * t + 2)) / 2;
      case Interpolation.easeInCubic:
        return t * t * t;
      case Interpolation.easeOutCubic:
        return 1 - (1 - t) * (1 - t) * (1 - t);
      case Interpolation.easeInOutCubic:
        return t < 0.5
            ? 4 * t * t * t
            : 1 - ((-2 * t + 2) * (-2 * t + 2) * (-2 * t + 2)) / 2;
      case Interpolation.easeInBack:
        return c3 * t * t * t - c1 * t * t;
      case Interpolation.easeOutBack:
        return 1 + c3 * (t - 1) * (t - 1) * (t - 1) + c1 * (t - 1) * (t - 1);
      case Interpolation.easeInOutBack:
        if (t < 0.5) {
          return ((2 * t) * (2 * t) * ((c2 + 1) * 2 * t - c2)) / 2;
        }
        return ((2 * t - 2) * (2 * t - 2) * ((c2 + 1) * (t * 2 - 2) + c2) + 2) /
            2;
      case Interpolation.bounce:
        return _bounceOut(t);
      case Interpolation.elastic:
        if (t == 0 || t == 1) return t;
        return -math.pow(2, 10 * t - 10) *
            math.sin((t * 10 - 10.75) * ((2 * math.pi) / 3));
      case Interpolation.custom:
        return _cubicBezier(t, kf.bx1, kf.by1, kf.bx2, kf.by2);
    }
  }

  /// Sample cubic-bezier (CSS style) at t in [0,1].
  static double _cubicBezier(
      double t, double x1, double y1, double x2, double y2) {
    // Solve for parameter u where Bezier_x(u) ≈ t, then return Bezier_y(u).
    double bez(double a, double b, double c, double d, double u) {
      final u2 = u * u;
      final u3 = u2 * u;
      final mu = 1 - u;
      final mu2 = mu * mu;
      final mu3 = mu2 * mu;
      return mu3 * a + 3 * mu2 * u * b + 3 * mu * u2 * c + u3 * d;
    }

    // Newton-Raphson for x
    var u = t;
    for (var i = 0; i < 8; i++) {
      final x = bez(0, x1, x2, 1, u) - t;
      if (x.abs() < 1e-6) break;
      final dx = 3 * (1 - u) * (1 - u) * (x1 - 0) +
          6 * (1 - u) * u * (x2 - x1) +
          3 * u * u * (1 - x2);
      if (dx.abs() < 1e-6) break;
      u = (u - x / dx).clamp(0.0, 1.0);
    }
    return bez(0, y1, y2, 1, u);
  }

  static double _bounceOut(double t) {
    const n1 = 7.5625;
    const d1 = 2.75;
    if (t < 1 / d1) return n1 * t * t;
    if (t < 2 / d1) {
      t -= 1.5 / d1;
      return n1 * t * t + 0.75;
    }
    if (t < 2.5 / d1) {
      t -= 2.25 / d1;
      return n1 * t * t + 0.9375;
    }
    t -= 2.625 / d1;
    return n1 * t * t + 0.984375;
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
