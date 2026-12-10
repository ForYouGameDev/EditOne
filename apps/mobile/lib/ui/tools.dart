import 'package:flutter/material.dart';

/// One entry in the bottom toolbar. [children] makes it a folder (tap opens
/// the next level, a back arrow returns).
class Tool {
  const Tool(
    this.id,
    this.label,
    this.icon, {
    this.children = const [],
    this.ai = false,
    this.isNew = false,
    this.ready = false,
  });

  final String id;
  final String label;
  final IconData icon;
  final List<Tool> children;

  /// Shows the sparkle / AI badge like CapCut. These need a model or a cloud
  /// service, so most are not built yet.
  final bool ai;
  final bool isNew;

  /// True when the tool actually does something in this build.
  final bool ready;

  bool get isFolder => children.isNotEmpty;
}

/// Tool tree taken from the CapCut screenshots in "Capcut tools list.pdf".
/// `ready: true` means implemented; everything else shows "coming soon".
const editTools = <Tool>[
  Tool('split', 'Split', Icons.content_cut, ready: true),
  Tool('volume', 'Volume', Icons.volume_up_outlined, ready: true),
  Tool('animations', 'Animations', Icons.play_circle_outline),
  Tool('clip_effects', 'Effects', Icons.auto_awesome_outlined, ready: true),
  Tool('keyframes', 'Keyframes', Icons.show_chart, ready: true),
  Tool('delete', 'Delete', Icons.delete_outline, ready: true),
  Tool('speed', 'Speed', Icons.speed, ready: true),
  Tool('beats', 'Beats', Icons.flag_outlined, ready: true),
  Tool('zoom_cut', 'Zoom cut', Icons.zoom_in_map, ready: true),
  Tool('captions', 'Captions', Icons.closed_caption, ready: true),
  Tool('stickers', 'Stickers', Icons.emoji_emotions_outlined, ready: true),
  Tool('text_style', 'Text style', Icons.text_fields, ready: true),
  Tool('audio_fade', 'Audio fade', Icons.graphic_eq, ready: true),
  Tool('reduce_noise', 'Reduce noise', Icons.hearing_disabled_outlined, ready: true),
  Tool('ai_extend', 'AI extend', Icons.open_in_full, ai: true),
  Tool('crop', 'Crop', Icons.crop, ready: true),
  Tool('duplicate', 'Duplicate', Icons.copy_outlined, ready: true),
  Tool('replace', 'Replace', Icons.swap_horiz, ready: true),
  Tool('overlay_clip', 'Overlay', Icons.layers_outlined, ready: true),
  Tool('adjust', 'Adjust', Icons.tune, ready: true),
  Tool('filters', 'Filters', Icons.filter_vintage_outlined, ready: true),
  Tool('retouch', 'Retouch', Icons.face_retouching_natural),
  Tool('video_quality', 'Video quality', Icons.hd_outlined),
  Tool('remove_bg', 'Remove BG', Icons.person_remove_outlined, ready: true, isNew: true),
  Tool('ai_remove', 'AI remove', Icons.cleaning_services_outlined, ai: true),
  Tool('ai_expand', 'AI expand', Icons.fit_screen_outlined, ai: true),
  Tool('ai_remix', 'AI remix', Icons.brush_outlined, ai: true),
  Tool('eye_contact', 'Eye contact', Icons.visibility_outlined),
  // The screenshot cuts this one off at "Relig...", most likely "Relight".
  Tool('relight', 'Relight', Icons.light_mode_outlined),
  Tool('opacity', 'Opacity', Icons.opacity, ready: true),
  Tool('motion_blur', 'Motion blur', Icons.blur_linear, ready: true),
  Tool('lip_sync', 'Lip sync', Icons.record_voice_over_outlined, ai: true),
  Tool('transform', 'Transform', Icons.transform, ready: true),
  Tool('auto_reframe', 'Auto reframe', Icons.aspect_ratio),
  Tool('stabilize', 'Stabilize', Icons.vibration),
  Tool('camera_tracking', 'Camera tracking', Icons.videocam_outlined, isNew: true),
  Tool('extract_audio', 'Extract audio', Icons.audiotrack_outlined, ready: true),
  Tool('isolate_voice', 'Isolate voice', Icons.mic_none),
  Tool('audio_effects', 'Audio effects', Icons.surround_sound_outlined),
  Tool('enhance_voice', 'Enhance voice', Icons.settings_voice_outlined),
  Tool('video_translator', 'Video translator', Icons.translate, ai: true),
  Tool('freeze', 'Freeze', Icons.pause_presentation_outlined, ready: true),
  Tool('reverse', 'Reverse', Icons.replay, ready: true),
  Tool('flip', 'Flip', Icons.flip, ready: true),
  Tool('ripple_delete', 'Ripple delete', Icons.delete_sweep, ready: true),
  Tool('mask', 'Mask', Icons.vignette_outlined, ready: true),
  Tool('unlink', 'Unlink', Icons.link_off),
  Tool('transcript_clip', 'Transcript', Icons.subtitles_outlined),
];

const effectTools = <Tool>[
  Tool('video_effects', 'Video effects', Icons.auto_fix_high, ready: true),
  Tool('transitions', 'Transitions', Icons.animation, ready: true),
  Tool('chroma_key', 'Chroma key', Icons.colorize, ready: true),
  Tool('color_grade', 'Color grade', Icons.gradient, ready: true),
  Tool('speed_ramp', 'Speed ramp', Icons.speed, ready: true),
  Tool('body_effects', 'Body effects', Icons.emoji_emotions_outlined),
  Tool('photo_effects', 'Photo effects', Icons.view_in_ar_outlined, isNew: true),
  Tool('ai_effects', 'AI effects', Icons.auto_awesome, ai: true),
];

const rootTools = <Tool>[
  Tool('edit', 'Edit', Icons.content_cut, children: editTools),
  Tool('audio', 'Audio', Icons.music_note_outlined, ready: true),
  Tool('text', 'Text', Icons.title, ready: true),
  Tool('effects', 'Effects', Icons.auto_awesome_outlined, children: effectTools),
  Tool('overlay', 'Overlay', Icons.layers_outlined, ready: true),
  Tool('captions', 'Captions', Icons.closed_caption_outlined),
  Tool('filters_root', 'Filters', Icons.filter_vintage_outlined, ready: true),
  Tool('adjust_root', 'Adjust', Icons.tune, ready: true),
  Tool('stickers', 'Stickers', Icons.emoji_symbols_outlined),
  Tool('generate_media', 'Generate media', Icons.add_photo_alternate_outlined, ai: true),
  Tool('ai_avatar', 'AI avatar', Icons.account_box_outlined, ai: true),
  Tool('transcript', 'Transcript', Icons.subtitles_outlined),
  Tool('aspect', 'Aspect ratio', Icons.crop_square, ready: true),
  Tool('background', 'Background', Icons.texture),
  Tool('templates', 'Templates', Icons.dashboard_customize_outlined),
];
