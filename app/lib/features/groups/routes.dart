import 'package:go_router/go_router.dart';

import '../home_game/ui/finish_session_screen.dart';
import '../home_game/ui/new_session_screen.dart';
import '../home_game/ui/session_screen.dart';
import 'ui/group_detail_screen.dart';

/// Unterseiten von /groups (Gruppe, Abend, Abrechnung).
final List<RouteBase> groupRoutes = [
  GoRoute(
    path: ':groupId',
    builder: (_, state) =>
        GroupDetailScreen(groupId: state.pathParameters['groupId']!),
    routes: [
      GoRoute(
        path: 'new-session',
        builder: (_, state) =>
            NewSessionScreen(groupId: state.pathParameters['groupId']!),
      ),
      GoRoute(
        path: 'sessions/:sessionId',
        builder: (_, state) => SessionScreen(
          groupId: state.pathParameters['groupId']!,
          sessionId: state.pathParameters['sessionId']!,
        ),
        routes: [
          GoRoute(
            path: 'finish',
            builder: (_, state) => FinishSessionScreen(
              groupId: state.pathParameters['groupId']!,
              sessionId: state.pathParameters['sessionId']!,
            ),
          ),
        ],
      ),
    ],
  ),
];
