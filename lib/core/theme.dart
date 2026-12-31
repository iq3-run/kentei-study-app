import 'package:material_ui/material_ui.dart';

const _inkColor = Color(0xFF2F5D8C);

/// Marks what is right: a correct answer, a passed exam.
const _okLight = Color(0xFF1F7A4D);
const _okDark = Color(0xFF7FD8A6);

ThemeData buildTheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: _inkColor,
    tertiary: light ? _okLight : _okDark,
    onTertiary: light ? Colors.white : const Color(0xFF00391F),
    tertiaryContainer: light
        ? const Color(0xFFD5F0E0)
        : const Color(0xFF14452D),
    onTertiaryContainer: light
        ? const Color(0xFF0B3D25)
        : const Color(0xFFC4F0D7),
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: scheme,
    cardTheme: CardThemeData(
      elevation: 0,
      margin: const EdgeInsets.symmetric(vertical: 6),
      color: scheme.surfaceContainer,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );
}
