import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../blind_timer/ui/blind_timer_screen.dart';
import '../groups/ui/groups_screen.dart';
import '../groups/routes.dart';
import '../lessons/routes.dart';
import '../lessons/ui/lessons_screen.dart';
import '../online_table/routes.dart';
import '../online_table/ui/online_screen.dart';
import '../profile/ui/profile_screen.dart';

/// Ein Tab der unteren Navigation. Neue Bereiche (z. B. Stufe 2 "Online")
/// tragen sich hier mit einem eigenen Eintrag ein.
class AppTab {
  const AppTab({
    required this.path,
    required this.label,
    required this.icon,
    required this.builder,
    this.routes = const [],
  });

  final String path;
  final String label;
  final IconData icon;
  final Widget Function() builder;

  /// Unterseiten, relativ zu [path].
  final List<RouteBase> routes;
}

final appTabs = <AppTab>[
  AppTab(
    path: '/groups',
    label: 'Runden',
    icon: Icons.groups_outlined,
    builder: () => const GroupsScreen(),
    routes: groupRoutes,
  ),
  AppTab(
    path: '/online',
    label: 'Online',
    icon: Icons.style_outlined,
    builder: () => const OnlineScreen(),
    routes: onlineRoutes,
  ),
  AppTab(
    path: '/timer',
    label: 'Timer',
    icon: Icons.timer_outlined,
    builder: () => const BlindTimerScreen(),
  ),
  AppTab(
    path: '/lessons',
    label: 'Lernen',
    icon: Icons.school_outlined,
    builder: () => const LessonsScreen(),
    routes: lessonRoutes,
  ),
  AppTab(
    path: '/profile',
    label: 'Profil',
    icon: Icons.person_outline,
    builder: () => const ProfileScreen(),
  ),
];
