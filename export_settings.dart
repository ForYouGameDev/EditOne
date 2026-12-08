/// Export options, mirroring the CapCut export sheet:
/// resolution 480p..4K, frame rate 24..60, bitrate 5..100 Mbps, video or GIF.
enum Resolution { p480, p720, p1080, k2, k4 }

extension ResolutionInfo on Resolution {
  String get label => switch (this) {
        Resolution.p480 => '480p',
        Resolution.p720 => '720p',
        Resolution.p1080 => '1080p',
        Resolution.k2 => '2K',
        Resolution.k4 => '4K',
      };

  /// Short side of the output frame.
  int get shortSide => switch (this) {
        Resolution.p480 => 480,
        Resolution.p720 => 720,
        Resolution.p1080 => 1080,
        Resolution.k2 => 1440,
        Resolution.k4 => 2160,
      };

  /// Recommended bitrate (Mbps) shown as a hint, same ticks as the CapCut slider.
  int get recommendedMbps => switch (this) {
        Resolution.p480 => 5,
        Resolution.p720 => 10,
        Resolution.p1080 => 20,
        Resolution.k2 => 50,
        Resolution.k4 => 100,
      };
}

enum ExportKind { video, gif }

class ExportSettings {
  const ExportSettings({
    this.kind = ExportKind.video,
    this.resolution = Resolution.p720,
    this.fps = 30,
    this.bitrateMbps = 10,
    this.opticalFlow = false,
    this.aiUhd = false,
  });

  static const fpsOptions = [24, 25, 30, 50, 60];
  static const bitrateOptions = [5, 10, 20, 50, 100];

  final ExportKind kind;
  final Resolution resolution;
  final int fps;
  final int bitrateMbps;

  /// Frame interpolation (minterpolate). Slow, off by default.
  final bool opticalFlow;

  /// Placeholder for the AI upscaler. Not implemented yet.
  final bool aiUhd;

  ExportSettings copyWith({
    ExportKind? kind,
    Resolution? resolution,
    int? fps,
    int? bitrateMbps,
    bool? opticalFlow,
    bool? aiUhd,
  }) {
    return ExportSettings(
      kind: kind ?? this.kind,
      resolution: resolution ?? this.resolution,
      fps: fps ?? this.fps,
      bitrateMbps: bitrateMbps ?? this.bitrateMbps,
      opticalFlow: opticalFlow ?? this.opticalFlow,
      aiUhd: aiUhd ?? this.aiUhd,
    );
  }

  /// Rough size estimate in MB: video bitrate plus 128 kbps audio.
  double estimatedMegabytes(double durationSeconds) {
    final mbps = bitrateMbps + 0.128;
    return mbps * durationSeconds / 8;
  }
}
