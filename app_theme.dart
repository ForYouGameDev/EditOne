import 'package:flutter/material.dart';

class AppColors {
  static const background = Color(0xFF121212);
  static const panel = Color(0xFF1C1C1C);
  static const panelHigh = Color(0xFF2A2A2A);
  static const accent = Color(0xFF18C8DA);
  static const text = Color(0xFFEDEDED);
  static const textDim = Color(0xFF8A8A8A);
  static const effectTrack = Color(0xFF6C4DF6);
}

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: AppColors.background,
    colorScheme: base.colorScheme.copyWith(
      primary: AppColors.accent,
      surface: AppColors.panel,
    ),
    sliderTheme: const SliderThemeData(
      activeTrackColor: AppColors.accent,
      thumbColor: Colors.white,
      inactiveTrackColor: Color(0xFF3A3A3A),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.all(Colors.white),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? AppColors.accent : const Color(0xFF3A3A3A),
      ),
    ),
  );
}

String formatTime(int ms) {
  final totalSeconds = ms ~/ 1000;
  final m = (totalSeconds ~/ 60).toString().padLeft(2, '0');
  final s = (totalSeconds % 60).toString().padLeft(2, '0');
  return '$m:$s';
}
