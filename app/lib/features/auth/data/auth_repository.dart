import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(supabaseProvider)),
);

class AuthRepository {
  AuthRepository(this._client);
  final SupabaseClient _client;

  Future<void> signIn({required String email, required String password}) =>
      _client.auth.signInWithPassword(email: email.trim(), password: password);

  /// Registriert ein Konto. Der Anzeigename landet über einen DB-Trigger in `profiles`.
  Future<void> signUp({
    required String email,
    required String password,
    required String displayName,
  }) => _client.auth.signUp(
    email: email.trim(),
    password: password,
    data: {'display_name': displayName.trim()},
  );

  Future<void> signOut() => _client.auth.signOut();
}

/// Übersetzt Supabase-Fehler in kurze deutsche Meldungen.
String authErrorMessage(Object error) {
  if (error is AuthException) {
    final m = error.message.toLowerCase();
    if (m.contains('invalid login')) return 'E-Mail oder Passwort falsch.';
    if (m.contains('already registered')) {
      return 'Diese E-Mail ist schon registriert.';
    }
    if (m.contains('password')) return 'Passwort zu schwach (mind. 6 Zeichen).';
    if (m.contains('email not confirmed')) {
      return 'Bitte bestätige zuerst deine E-Mail.';
    }
    return error.message;
  }
  return 'Etwas ist schiefgelaufen. Bitte versuch es nochmal.';
}
