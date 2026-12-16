import 'package:go_router/go_router.dart';

import 'ui/hand_history_screen.dart';
import 'ui/online_stats_screen.dart';

/// Unterseiten von /online.
final List<RouteBase> onlineRoutes = [
  GoRoute(path: 'history', builder: (_, _) => const HandHistoryScreen()),
  GoRoute(path: 'stats', builder: (_, _) => const OnlineStatsScreen()),
];
