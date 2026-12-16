import 'package:go_router/go_router.dart';

import '../quiz/ui/quiz_screen.dart';
import 'ui/lesson_screen.dart';

/// Unterseiten von /lessons.
final List<RouteBase> lessonRoutes = [
  // Stufe 3: Quiz (muss vor :lessonId stehen)
  GoRoute(path: 'quiz', builder: (_, _) => const QuizScreen()),
  GoRoute(
    path: ':lessonId',
    builder: (_, state) =>
        LessonScreen(lessonId: state.pathParameters['lessonId']!),
  ),
];
