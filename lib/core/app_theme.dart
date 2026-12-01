import 'package:flutter/material.dart';

abstract final class AppTheme {
  static const _seed = Color(0xFF2C2C2C);

  static final light = _build(
    brightness: Brightness.light,
    primary: _seed,
    secondary: const Color(0xFF5C5C5C),
    surface: Colors.white,
    elevatedSurface: const Color(0xFFF5F5F5),
    divider: const Color(0xFFE0E0E0),
    buttonBackground: _seed,
    buttonForeground: Colors.white,
    icon: const Color(0xFF5C5C5C),
  );

  static final dark = _build(
    brightness: Brightness.dark,
    primary: const Color(0xFFE0E0E0),
    secondary: const Color(0xFFB0B0B0),
    surface: const Color(0xFF1A1A1A),
    elevatedSurface: _seed,
    divider: const Color(0xFF3C3C3C),
    buttonBackground: Colors.white,
    buttonForeground: Colors.black,
    icon: const Color(0xFFE0E0E0),
  );

  static ThemeData _build({
    required Brightness brightness,
    required Color primary,
    required Color secondary,
    required Color surface,
    required Color elevatedSurface,
    required Color divider,
    required Color buttonBackground,
    required Color buttonForeground,
    required Color icon,
  }) {
    final radius = BorderRadius.circular(12);
    return ThemeData(
      colorScheme: ColorScheme.fromSeed(
        seedColor: _seed,
        brightness: brightness,
        primary: primary,
        secondary: secondary,
        surface: surface,
        surfaceContainerHighest: elevatedSurface,
      ),
      useMaterial3: true,
      scaffoldBackgroundColor: surface,
      appBarTheme: AppBarTheme(
        elevation: 0,
        centerTitle: true,
        backgroundColor: surface,
        foregroundColor: primary,
      ),
      dividerColor: divider,
      cardTheme: CardThemeData(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: divider),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          elevation: 0,
          backgroundColor: buttonBackground,
          foregroundColor: buttonForeground,
          shape: RoundedRectangleBorder(borderRadius: radius),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(foregroundColor: icon),
      ),
    );
  }
}
