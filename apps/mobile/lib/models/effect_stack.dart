import 'package:flutter/foundation.dart';

import 'keyframe.dart';

/// Transition between two adjacent clips on the same track.
enum TransitionType { none, dissolve, fadeBlack, fadeWhite, wipeLeft, wipeRight, slideUp, zoom }

extension TransitionTypeInfo on TransitionType {
  String get label => switch (this) {
        TransitionType.none => 'None',
        TransitionType.dissolve => 'Dissolve',
        TransitionType.fadeBlack => 'Fade Black',
        TransitionType.fadeWhite => 'Fade White',
        TransitionType.wipeLeft => 'Wipe Left',
        TransitionType.wipeRight => 'Wipe Right',
        TransitionType.slideUp => 'Slide Up',
        TransitionType.zoom => 'Zoom',
      };
}

@immutable
class ClipTransition {
  const ClipTransition({
    this.type = TransitionType.none,
    this.durationMs = 500,
  });

  final TransitionType type;
  final int durationMs;

  ClipTransition copyWith({TransitionType? type, int? durationMs}) =>
      ClipTransition(type: type ?? this.type, durationMs: durationMs ?? this.durationMs);

  Map<String, dynamic> toJson() => {'type': type.name, 'durationMs': durationMs};

  static ClipTransition fromJson(Map<String, dynamic> j) => ClipTransition(
        type: TransitionType.values.firstWhere(
          (e) => e.name == j['type'],
          orElse: () => TransitionType.none,
        ),
        durationMs: j['durationMs'] as int? ?? 500,
      );
}

/// Mask shape applied to a clip during export / (limited) preview.
enum MaskShape { none, rectangle, circle, linearGradient }

@immutable
class ClipMask {
  const ClipMask({
    this.shape = MaskShape.none,
    this.centerX = 0.5,
    this.centerY = 0.5,
    this.width = 1.0,
    this.height = 1.0,
    this.feather = 0.0,
    this.invert = false,
  });

  final MaskShape shape;
  final double centerX;
  final double centerY;
  final double width;
  final double height;
  final double feather; // 0..1
  final bool invert;

  bool get enabled => shape != MaskShape.none;

  ClipMask copyWith({
    MaskShape? shape,
    double? centerX,
    double? centerY,
    double? width,
    double? height,
    double? feather,
    bool? invert,
  }) =>
      ClipMask(
        shape: shape ?? this.shape,
        centerX: centerX ?? this.centerX,
        centerY: centerY ?? this.centerY,
        width: width ?? this.width,
        height: height ?? this.height,
        feather: feather ?? this.feather,
        invert: invert ?? this.invert,
      );

  Map<String, dynamic> toJson() => {
        'shape': shape.name,
        'centerX': centerX,
        'centerY': centerY,
        'width': width,
        'height': height,
        'feather': feather,
        'invert': invert,
      };

  static ClipMask fromJson(Map<String, dynamic> j) => ClipMask(
        shape: MaskShape.values.firstWhere(
          (e) => e.name == j['shape'],
          orElse: () => MaskShape.none,
        ),
        centerX: (j['centerX'] as num?)?.toDouble() ?? 0.5,
        centerY: (j['centerY'] as num?)?.toDouble() ?? 0.5,
        width: (j['width'] as num?)?.toDouble() ?? 1.0,
        height: (j['height'] as num?)?.toDouble() ?? 1.0,
        feather: (j['feather'] as num?)?.toDouble() ?? 0.0,
        invert: j['invert'] as bool? ?? false,
      );
}

/// Chroma-key (green/blue screen) parameters.
@immutable
class ChromaKey {
  const ChromaKey({
    this.enabled = false,
    this.hue = 120, // green default
    this.similarity = 0.1,
    this.blend = 0.1,
    this.spill = 0.0,
  });

  final bool enabled;
  final double hue; // 0..360
  final double similarity;
  final double blend;
  final double spill;

  ChromaKey copyWith({
    bool? enabled,
    double? hue,
    double? similarity,
    double? blend,
    double? spill,
  }) =>
      ChromaKey(
        enabled: enabled ?? this.enabled,
        hue: hue ?? this.hue,
        similarity: similarity ?? this.similarity,
        blend: blend ?? this.blend,
        spill: spill ?? this.spill,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'hue': hue,
        'similarity': similarity,
        'blend': blend,
        'spill': spill,
      };

  static ChromaKey fromJson(Map<String, dynamic> j) => ChromaKey(
        enabled: j['enabled'] as bool? ?? false,
        hue: (j['hue'] as num?)?.toDouble() ?? 120,
        similarity: (j['similarity'] as num?)?.toDouble() ?? 0.1,
        blend: (j['blend'] as num?)?.toDouble() ?? 0.1,
        spill: (j['spill'] as num?)?.toDouble() ?? 0.0,
      );
}

/// Color grade beyond simple brightness/contrast/saturation.
@immutable
class ColorGrade {
  const ColorGrade({
    this.exposure = 0.0,
    this.highlights = 0.0,
    this.shadows = 0.0,
    this.temperature = 0.0,
    this.tint = 0.0,
    this.vignette = 0.0,
  });

  final double exposure; // -1..1
  final double highlights; // -1..1
  final double shadows; // -1..1
  final double temperature; // -1..1 (cool..warm)
  final double tint; // -1..1 (green..magenta)
  final double vignette; // 0..1

  ColorGrade copyWith({
    double? exposure,
    double? highlights,
    double? shadows,
    double? temperature,
    double? tint,
    double? vignette,
  }) =>
      ColorGrade(
        exposure: exposure ?? this.exposure,
        highlights: highlights ?? this.highlights,
        shadows: shadows ?? this.shadows,
        temperature: temperature ?? this.temperature,
        tint: tint ?? this.tint,
        vignette: vignette ?? this.vignette,
      );

  Map<String, dynamic> toJson() => {
        'exposure': exposure,
        'highlights': highlights,
        'shadows': shadows,
        'temperature': temperature,
        'tint': tint,
        'vignette': vignette,
      };

  static ColorGrade fromJson(Map<String, dynamic> j) => ColorGrade(
        exposure: (j['exposure'] as num?)?.toDouble() ?? 0,
        highlights: (j['highlights'] as num?)?.toDouble() ?? 0,
        shadows: (j['shadows'] as num?)?.toDouble() ?? 0,
        temperature: (j['temperature'] as num?)?.toDouble() ?? 0,
        tint: (j['tint'] as num?)?.toDouble() ?? 0,
        vignette: (j['vignette'] as num?)?.toDouble() ?? 0,
      );
}

/// Text / title overlay data for text-track clips.
@immutable
class TitleData {
  const TitleData({
    this.text = 'Title',
    this.fontSize = 48,
    this.colorArgb = 0xFFFFFFFF,
    this.strokeArgb = 0x00000000,
    this.strokeWidth = 0,
    this.backgroundArgb = 0x00000000,
    this.align = 'center',
    this.bold = true,
  });

  final String text;
  final double fontSize;
  final int colorArgb;
  final int strokeArgb;
  final double strokeWidth;
  final int backgroundArgb;
  final String align;
  final bool bold;

  TitleData copyWith({
    String? text,
    double? fontSize,
    int? colorArgb,
    int? strokeArgb,
    double? strokeWidth,
    int? backgroundArgb,
    String? align,
    bool? bold,
  }) =>
      TitleData(
        text: text ?? this.text,
        fontSize: fontSize ?? this.fontSize,
        colorArgb: colorArgb ?? this.colorArgb,
        strokeArgb: strokeArgb ?? this.strokeArgb,
        strokeWidth: strokeWidth ?? this.strokeWidth,
        backgroundArgb: backgroundArgb ?? this.backgroundArgb,
        align: align ?? this.align,
        bold: bold ?? this.bold,
      );

  Map<String, dynamic> toJson() => {
        'text': text,
        'fontSize': fontSize,
        'colorArgb': colorArgb,
        'strokeArgb': strokeArgb,
        'strokeWidth': strokeWidth,
        'backgroundArgb': backgroundArgb,
        'align': align,
        'bold': bold,
      };

  static TitleData fromJson(Map<String, dynamic> j) => TitleData(
        text: j['text'] as String? ?? 'Title',
        fontSize: (j['fontSize'] as num?)?.toDouble() ?? 48,
        colorArgb: j['colorArgb'] as int? ?? 0xFFFFFFFF,
        strokeArgb: j['strokeArgb'] as int? ?? 0,
        strokeWidth: (j['strokeWidth'] as num?)?.toDouble() ?? 0,
        backgroundArgb: j['backgroundArgb'] as int? ?? 0,
        align: j['align'] as String? ?? 'center',
        bold: j['bold'] as bool? ?? true,
      );
}

/// Speed ramp: two keyframes of speed across the clip (start speed → end speed).
@immutable
class SpeedRamp {
  const SpeedRamp({
    this.enabled = false,
    this.startSpeed = 1.0,
    this.endSpeed = 1.0,
  });

  final bool enabled;
  final double startSpeed;
  final double endSpeed;

  SpeedRamp copyWith({bool? enabled, double? startSpeed, double? endSpeed}) =>
      SpeedRamp(
        enabled: enabled ?? this.enabled,
        startSpeed: startSpeed ?? this.startSpeed,
        endSpeed: endSpeed ?? this.endSpeed,
      );

  Map<String, dynamic> toJson() => {
        'enabled': enabled,
        'startSpeed': startSpeed,
        'endSpeed': endSpeed,
      };

  static SpeedRamp fromJson(Map<String, dynamic> j) => SpeedRamp(
        enabled: j['enabled'] as bool? ?? false,
        startSpeed: (j['startSpeed'] as num?)?.toDouble() ?? 1.0,
        endSpeed: (j['endSpeed'] as num?)?.toDouble() ?? 1.0,
      );
}

/// Re-export keyframe types for convenience at this layer.
export 'keyframe.dart';
