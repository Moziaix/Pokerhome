/// Laufzeit-Konfiguration, per `--dart-define` gesetzt:
///
///   flutter run --dart-define=SUPABASE_URL=https://xyz.supabase.co \
///               --dart-define=SUPABASE_PUBLISHABLE_KEY=sb_publishable_...
///
/// Oder bequemer: `--dart-define-from-file=env.json` (siehe env.example.json).
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
  );

  /// Adresse des Colyseus-Spielservers (Stufe 2).
  static const gameServerUrl = String.fromEnvironment(
    'GAME_SERVER_URL',
    defaultValue: 'ws://localhost:2567',
  );

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
