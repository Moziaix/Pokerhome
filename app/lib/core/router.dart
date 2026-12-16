import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../features/auth/ui/login_screen.dart';
import '../features/auth/ui/setup_missing_screen.dart';
import '../features/shell/app_shell.dart';
import '../features/shell/tabs.dart';
import 'config.dart';
import 'supabase.dart';

final routerProvider = Provider<GoRouter>((ref) {
  if (!AppConfig.isConfigured) {
    return GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const SetupMissingScreen()),
      ],
    );
  }

  final client = ref.watch(supabaseProvider);
  final refresh = _StreamListenable(client.auth.onAuthStateChange);
  ref.onDispose(refresh.dispose);

  return GoRouter(
    initialLocation: appTabs.first.path,
    refreshListenable: refresh,
    redirect: (context, state) {
      final loggedIn = client.auth.currentSession != null;
      final atLogin = state.matchedLocation == '/login';
      if (!loggedIn) return atLogin ? null : '/login';
      if (atLogin) return appTabs.first.path;
      return null;
    },
    routes: [
      GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
      StatefulShellRoute.indexedStack(
        builder: (context, state, shell) => AppShell(shell: shell),
        branches: [
          for (final tab in appTabs)
            StatefulShellBranch(
              routes: [
                GoRoute(
                  path: tab.path,
                  builder: (_, _) => tab.builder(),
                  routes: tab.routes,
                ),
              ],
            ),
        ],
      ),
    ],
  );
});

class _StreamListenable extends ChangeNotifier {
  _StreamListenable(Stream<AuthState> stream) {
    _sub = stream.listen((_) => notifyListeners());
  }
  late final StreamSubscription<AuthState> _sub;

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }
}
