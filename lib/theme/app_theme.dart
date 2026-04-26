import 'package:flutter/material.dart';

class AppTheme {
  // ── Dark Theme Colors ────────────────────────────
  static const Color primary    = Color(0xFF4B9EFF);
  static const Color background = Color(0xFF0A0A0A);
  static const Color surface    = Color(0xFF141414);
  static const Color cardColor  = Color(0xFF1E1E1E);
  static const Color textLight  = Color(0xFFFFFFFF);
  static const Color textGray   = Color(0xFF9E9E9E);
  static const Color accent     = Color(0xFF4B9EFF);

  // ── Light Theme Colors ───────────────────────────
  static const Color lightBg      = Color(0xFFF2F2F2);
  static const Color lightSurface = Color(0xFFFFFFFF);
  static const Color lightCard    = Color(0xFFE8E8E8);
  static const Color lightText    = Color(0xFF0A0A0A);
  static const Color lightTextSub = Color(0xFF555555);

  // ── Dark ThemeData ───────────────────────────────
  static ThemeData darkTheme = ThemeData(
    brightness: Brightness.dark,
    scaffoldBackgroundColor: background,
    primaryColor: primary,
    colorScheme: const ColorScheme.dark(
      primary: primary,
      secondary: accent,
      surface: surface,
    ),
    // FIX: Arial is not bundled on Android TV / FireStick.
    // Roboto is the Android system font — always available,
    // and visually very close to Arial. No assets needed.
    fontFamily: 'Roboto',
    textTheme: const TextTheme(
      bodyLarge:  TextStyle(color: textLight, fontSize: 16),
      bodyMedium: TextStyle(color: textLight, fontSize: 14),
      bodySmall:  TextStyle(color: textGray,  fontSize: 12),
    ),
  );

  // ── Light ThemeData ──────────────────────────────
  static ThemeData lightTheme = ThemeData(
    brightness: Brightness.light,
    scaffoldBackgroundColor: lightBg,
    primaryColor: primary,
    colorScheme: const ColorScheme.light(
      primary: primary,
      secondary: accent,
      surface: lightSurface,
    ),
    fontFamily: 'Roboto',
    textTheme: const TextTheme(
      bodyLarge:  TextStyle(color: lightText,    fontSize: 16),
      bodyMedium: TextStyle(color: lightText,    fontSize: 14),
      bodySmall:  TextStyle(color: lightTextSub, fontSize: 12),
    ),
  );
}