import 'package:flutter/material.dart';

class AppTheme {
  // Deep obsidian black & royal purple color palette
  static const Color background = Color(0xFF07050B);
  static const Color surface = Color(0xFF0C0817);
  static const Color surfaceLight = Color(0xFF130D24);
  static const Color primaryPurple = Color(0xFFA855F7);
  static const Color deepPurple = Color(0xFF7C3AED);
  static const Color accentIndigo = Color(0xFF6366F1);
  static const Color textWhite = Color(0xFFFFFFFF);
  static const Color textMuted = Color(0xFFA1A1AA);
  static const Color borderPurple = Color(0x33A855F7); // 20% opacity

  // Clean White & Royal Purple light palette
  static const Color lightBackground = Color(0xFFFFFFFF);
  static const Color lightSurface = Color(0xFFF6F3FC);
  static const Color lightSurfaceLight = Color(0xFFEDE7FA);
  static const Color lightTextInk = Color(0xFF110B1F);
  static const Color lightTextMuted = Color(0xFF5B5270);
  static const Color lightBorderPurple = Color(0x339333EA);

  static ThemeData get darkTheme {
    return ThemeData(
      brightness: Brightness.dark,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      scaffoldBackgroundColor: background,
      primaryColor: primaryPurple,
      colorScheme: const ColorScheme.dark(
        primary: primaryPurple,
        secondary: accentIndigo,
        surface: surface,
      ),
      fontFamily: 'sans-serif',
      appBarTheme: const AppBarTheme(
        backgroundColor: surface,
        elevation: 0,
      ),
    );
  }

  static ThemeData get lightTheme {
    return ThemeData(
      brightness: Brightness.light,
      visualDensity: VisualDensity.adaptivePlatformDensity,
      scaffoldBackgroundColor: lightBackground,
      primaryColor: deepPurple,
      colorScheme: const ColorScheme.light(
        primary: deepPurple,
        secondary: primaryPurple,
        surface: lightSurface,
      ),
      fontFamily: 'sans-serif',
      appBarTheme: const AppBarTheme(
        backgroundColor: lightBackground,
        foregroundColor: lightTextInk,
        elevation: 0,
      ),
    );
  }
}

class AppColors {
  final bool isDark;
  final Color background;
  final Color surface;
  final Color surfaceLight;
  final Color iconWell;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color accent;
  final Color border;
  final Color divider;
  final Color sliderInactive;

  const AppColors._({
    required this.isDark,
    required this.background,
    required this.surface,
    required this.surfaceLight,
    required this.iconWell,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.accent,
    required this.border,
    required this.divider,
    required this.sliderInactive,
  });

  factory AppColors.of(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (isDark) {
      return const AppColors._(
        isDark: true,
        background: AppTheme.background,
        surface: AppTheme.surface,
        surfaceLight: AppTheme.surfaceLight,
        iconWell: Colors.black,
        textPrimary: Colors.white,
        textSecondary: Colors.white70,
        textMuted: AppTheme.textMuted,
        accent: AppTheme.primaryPurple,
        border: AppTheme.borderPurple,
        divider: Colors.white10,
        sliderInactive: Colors.white24,
      );
    }
    return const AppColors._(
      isDark: false,
      background: AppTheme.lightBackground,
      surface: AppTheme.lightSurface,
      surfaceLight: AppTheme.lightSurfaceLight,
      iconWell: Colors.white,
      textPrimary: AppTheme.lightTextInk,
      textSecondary: Color(0xFF3F3852),
      textMuted: AppTheme.lightTextMuted,
      accent: Color(0xFF7E22CE),
      border: AppTheme.lightBorderPurple,
      divider: Color(0x1A110B1F),
      sliderInactive: Color(0x24110B1F),
    );
  }
}
