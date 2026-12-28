import 'package:material_ui/material_ui.dart';

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: const Color(0xFF155EEF),
    brightness: brightness,
  );
  return ThemeData(
    useMaterial3: false,
    colorScheme: scheme,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );
}
