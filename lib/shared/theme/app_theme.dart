import 'package:flutter/material.dart';
abstract final class AppTheme {
  static const background = Color(0xFF15191B);
  static const surface = Color(0xFF222729);
  static const accent = Color(0xFFB4DB91);
  static const text = Color(0xFFE7E9E5);
  static const muted = Color(0xFFB0B9B7);
  static final ThemeData dark = ThemeData(
    useMaterial3: true, brightness: Brightness.dark,
    colorScheme: ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.dark)
      .copyWith(primary: accent, surface: surface, onSurface: text),
    scaffoldBackgroundColor: background,
    appBarTheme: const AppBarTheme(backgroundColor: background, foregroundColor: text),
  );
}
