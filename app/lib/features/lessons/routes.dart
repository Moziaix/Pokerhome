import 'package:go_router/go_router.dart';

import 'ui/lesson_screen.dart';

/// Unterseiten von /lessons.
final List<RouteBase> lessonRoutes = [
  GoRoute(
    path: ':lessonId',
    builder: (_, state) =>
        LessonScreen(lessonId: state.pathParameters['lessonId']!),
  ),
];
