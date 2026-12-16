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

/// Farbe für Gewinn/Verlust-Beträge.
Color netColor(BuildContext context, int cents) {
  if (cents > 0) return Colors.green.shade700;
  if (cents < 0) return Theme.of(context).colorScheme.error;
  return Theme.of(context).colorScheme.onSurfaceVariant;
}
