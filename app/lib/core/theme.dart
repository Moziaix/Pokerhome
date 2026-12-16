import 'package:material_ui/material_ui.dart';

/// Filz-Grün als Grundfarbe.
const feltGreen = Color(0xFF1B5E20);

ThemeData buildTheme(Brightness brightness) {
  final scheme = ColorScheme.fromSeed(
    seedColor: feltGreen,
    brightness: brightness,
  );
  return ThemeData(
    colorScheme: scheme,
    useMaterial3: true,
    inputDecorationTheme: const InputDecorationTheme(
      border: OutlineInputBorder(),
    ),
  );
}
