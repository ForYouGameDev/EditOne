import 'package:flutter/foundation.dart';

import 'aspect.dart';
import 'clip.dart';
import 'export_settings.dart';

/// Track kind on the multi-track timeline.
enum TrackType { video, image, audio, effect, overlay, text }

extension TrackTypeInfo on TrackType {
  String get label => switch (this) {
        TrackType.video => 'Video',
        TrackType.image => 'Photo',
        TrackType.audio => 'Audio',
        TrackType.effect => 'Effects',
        TrackType.overlay => 'Overlay',
        TrackType.text => 'Text',
      };
}

/// One media file imported into a project (shared by one or more clips).
@immutable
class MediaAsset {
  const MediaAsset({
    required this.id,
    required this.uri,
    required this.type,
    required this.durationMs,
    required this.width,
    required this.height,
    this.hasAudio = false,
    this.rotation = 0,
  });

  final String id;
  final String uri;
  final TrackType type; // video | image | audio
  final int durationMs;
  final int width;
  final int height;
  final bool hasAudio;
  final int rotation;

  double get ratio => height == 0 ? 16 / 9 : width / height;

  Map<String, dynamic> toJson() => {
        'id': id,
        'uri': uri,
        'type': type.name,
        'durationMs': durationMs,
        'width': width,
        'height': height,
        'hasAudio': hasAudio,
        'rotation': rotation,
      };

  static MediaAsset fromJson(Map<String, dynamic> j) => MediaAsset(
        id: j['id'] as String,
        uri: j['uri'] as String,
        type: TrackType.values.firstWhere(
          (e) => e.name == j['type'],
          orElse: () => TrackType.video,
        ),
        durationMs: j['durationMs'] as int? ?? 0,
        width: j['width'] as int? ?? 0,
        height: j['height'] as int? ?? 0,
        hasAudio: j['hasAudio'] as bool? ?? false,
        rotation: j['rotation'] as int? ?? 0,
      );
}

/// A named track that holds ordered clips. Effects live on their own track
/// (same structure as video/audio), not only as chips under a clip.
@immutable
class EditorTrack {
  const EditorTrack({
    required this.id,
    required this.type,
    required this.name,
    required this.order,
    this.muted = false,
    this.hidden = false,
    this.locked = false,
    this.volume = 1.0,
    this.clips = const [],
  });

  final String id;
  final TrackType type;
  final String name;
  final int order;
  final bool muted;
  final bool hidden;
  final bool locked;
  final double volume;
  final List<TimelineClip> clips;

  EditorTrack copyWith({
    String? name,
    int? order,
    bool? muted,
    bool? hidden,
    bool? locked,
    double? volume,
    List<TimelineClip>? clips,
  }) {
    return EditorTrack(
      id: id,
      type: type,
      name: name ?? this.name,
      order: order ?? this.order,
      muted: muted ?? this.muted,
      hidden: hidden ?? this.hidden,
      locked: locked ?? this.locked,
      volume: volume ?? this.volume,
      clips: clips ?? this.clips,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'type': type.name,
        'name': name,
        'order': order,
        'muted': muted,
        'hidden': hidden,
        'locked': locked,
        'volume': volume,
        'clips': clips.map((c) => c.toJson()).toList(),
      };

  static EditorTrack fromJson(Map<String, dynamic> j) => EditorTrack(
        id: j['id'] as String,
        type: TrackType.values.firstWhere(
          (e) => e.name == j['type'],
          orElse: () => TrackType.video,
        ),
        name: j['name'] as String? ?? 'Track',
        order: j['order'] as int? ?? 0,
        muted: j['muted'] as bool? ?? false,
        hidden: j['hidden'] as bool? ?? false,
        locked: j['locked'] as bool? ?? false,
        volume: (j['volume'] as num?)?.toDouble() ?? 1.0,
        clips: [
          for (final c in (j['clips'] as List? ?? const []))
            TimelineClip.fromJson(Map<String, dynamic>.from(c as Map)),
        ],
      );
}


@immutable
class TimelineMarker {
  const TimelineMarker({required this.id, required this.timeMs, this.label = ''});
  final String id;
  final int timeMs;
  final String label;
  Map<String, dynamic> toJson() => {'id': id, 'timeMs': timeMs, 'label': label};
  static TimelineMarker fromJson(Map<String, dynamic> j) => TimelineMarker(
        id: j['id'] as String,
        timeMs: j['timeMs'] as int? ?? 0,
        label: j['label'] as String? ?? '',
      );
}

/// Versioned project document. Schema version is bumped when the shape changes.
@immutable
class Project {
  const Project({
    required this.id,
    required this.name,
    required this.createdAt,
    required this.updatedAt,
    this.schemaVersion = currentSchema,
    this.aspect = AspectOption.original,
    this.originalRatio = 16 / 9,
    this.frameRate = 30,
    this.exportSettings = const ExportSettings(),
    this.assets = const [],
    this.tracks = const [],
    this.markers = const [],
  });

  static const int currentSchema = 2;

  final String id;
  final String name;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int schemaVersion;
  final AspectOption aspect;
  final double originalRatio;
  final int frameRate;
  final ExportSettings exportSettings;
  final List<MediaAsset> assets;
  final List<EditorTrack> tracks;
  final List<TimelineMarker> markers;

  /// All visual clips across video/image tracks, ordered by timeline start.
  List<TimelineClip> get mainClips {
    final out = <TimelineClip>[];
    for (final t in tracks) {
      if (t.type == TrackType.video || t.type == TrackType.image) {
        out.addAll(t.clips);
      }
    }
    out.sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
    return out;
  }

  /// Effect-track clips only.
  List<TimelineClip> get effectClips {
    final out = <TimelineClip>[];
    for (final t in tracks) {
      if (t.type == TrackType.effect) out.addAll(t.clips);
    }
    out.sort((a, b) => a.timelineStartMs.compareTo(b.timelineStartMs));
    return out;
  }

  int get totalMs {
    var maxEnd = 0;
    for (final t in tracks) {
      for (final c in t.clips) {
        final end = c.timelineStartMs + c.timelineMs;
        if (end > maxEnd) maxEnd = end;
      }
    }
    return maxEnd;
  }

  Project copyWith({
    String? name,
    DateTime? updatedAt,
    AspectOption? aspect,
    double? originalRatio,
    int? frameRate,
    ExportSettings? exportSettings,
    List<MediaAsset>? assets,
    List<EditorTrack>? tracks,
    List<TimelineMarker>? markers,
  }) {
    return Project(
      id: id,
      name: name ?? this.name,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      schemaVersion: schemaVersion,
      aspect: aspect ?? this.aspect,
      originalRatio: originalRatio ?? this.originalRatio,
      frameRate: frameRate ?? this.frameRate,
      exportSettings: exportSettings ?? this.exportSettings,
      assets: assets ?? this.assets,
      tracks: tracks ?? this.tracks,
      markers: markers ?? this.markers,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'createdAt': createdAt.toIso8601String(),
        'updatedAt': updatedAt.toIso8601String(),
        'schemaVersion': schemaVersion,
        'aspect': aspect.name,
        'originalRatio': originalRatio,
        'frameRate': frameRate,
        'exportSettings': {
          'kind': exportSettings.kind.name,
          'resolution': exportSettings.resolution.name,
          'fps': exportSettings.fps,
          'bitrateMbps': exportSettings.bitrateMbps,
          'opticalFlow': exportSettings.opticalFlow,
          'aiUhd': exportSettings.aiUhd,
        },
        'assets': assets.map((a) => a.toJson()).toList(),
        'tracks': tracks.map((t) => t.toJson()).toList(),
        'markers': markers.map((m) => m.toJson()).toList(),
      };

  static Project fromJson(Map<String, dynamic> j) {
    final es = j['exportSettings'] as Map<String, dynamic>? ?? const {};
    return Project(
      id: j['id'] as String,
      name: j['name'] as String? ?? 'Untitled',
      createdAt: DateTime.tryParse(j['createdAt'] as String? ?? '') ?? DateTime.now(),
      updatedAt: DateTime.tryParse(j['updatedAt'] as String? ?? '') ?? DateTime.now(),
      schemaVersion: j['schemaVersion'] as int? ?? 1,
      aspect: AspectOption.values.firstWhere(
        (e) => e.name == j['aspect'],
        orElse: () => AspectOption.original,
      ),
      originalRatio: (j['originalRatio'] as num?)?.toDouble() ?? 16 / 9,
      frameRate: j['frameRate'] as int? ?? 30,
      exportSettings: ExportSettings(
        kind: ExportKind.values.firstWhere(
          (e) => e.name == es['kind'],
          orElse: () => ExportKind.video,
        ),
        resolution: Resolution.values.firstWhere(
          (e) => e.name == es['resolution'],
          orElse: () => Resolution.p720,
        ),
        fps: es['fps'] as int? ?? 30,
        bitrateMbps: es['bitrateMbps'] as int? ?? 10,
        opticalFlow: es['opticalFlow'] as bool? ?? false,
        aiUhd: es['aiUhd'] as bool? ?? false,
      ),
      assets: [
        for (final a in (j['assets'] as List? ?? const []))
          MediaAsset.fromJson(Map<String, dynamic>.from(a as Map)),
      ],
      tracks: [
        for (final t in (j['tracks'] as List? ?? const []))
          EditorTrack.fromJson(Map<String, dynamic>.from(t as Map)),
      ],
      markers: [
        for (final m in (j['markers'] as List? ?? const []))
          TimelineMarker.fromJson(Map<String, dynamic>.from(m as Map)),
      ],
    );
  }

  /// Default empty project with main video + effects tracks.
  static Project empty({required String id, String name = 'Untitled'}) {
    final now = DateTime.now();
    return Project(
      id: id,
      name: name,
      createdAt: now,
      updatedAt: now,
      tracks: const [
        EditorTrack(id: 't_video', type: TrackType.video, name: 'Video', order: 0),
        EditorTrack(id: 't_overlay', type: TrackType.overlay, name: 'Overlay', order: 1),
        EditorTrack(id: 't_effect', type: TrackType.effect, name: 'Effects', order: 2),
        EditorTrack(id: 't_text', type: TrackType.text, name: 'Text', order: 3),
        EditorTrack(id: 't_audio', type: TrackType.audio, name: 'Audio', order: 4),
      ],
    );
  }
}
