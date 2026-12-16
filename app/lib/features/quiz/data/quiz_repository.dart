import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase.dart';
import '../domain/quiz.dart';

/// Lernfortschritt des angemeldeten Nutzers (Tabelle `quiz_progress`).
final quizProgressProvider = FutureProvider<QuizProgress>((ref) async {
  final row = await ref
      .watch(supabaseProvider)
      .from('quiz_progress')
      .select()
      .maybeSingle();
  return row == null ? QuizProgress() : QuizProgress.fromJson(row);
});

/// Speichert Fortschritt und Punktzahl nach einer Runde.
Future<void> saveQuizRun(WidgetRef ref, QuizRun run) async {
  final db = ref.read(supabaseProvider);
  final userId = db.auth.currentUser?.id;
  if (userId == null) return;
  await db.from('quiz_progress').upsert({
    'user_id': userId,
    ...run.progress.toJson(),
    'updated_at': DateTime.now().toUtc().toIso8601String(),
  });
  await db.from('quiz_scores').insert({
    'user_id': userId,
    'score': run.score,
    'correct': run.correctCount,
    'total': run.questions.length,
  });
  ref.invalidate(quizProgressProvider);
}
