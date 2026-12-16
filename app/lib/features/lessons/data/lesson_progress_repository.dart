import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase.dart';

/// IDs der erledigten Lektionen des angemeldeten Nutzers.
final lessonProgressProvider = FutureProvider<Set<String>>((ref) async {
  final rows = await ref
      .watch(supabaseProvider)
      .from('lesson_progress')
      .select('lesson_id');
  return rows.map((r) => r['lesson_id'] as String).toSet();
});

Future<void> setLessonDone(WidgetRef ref, String lessonId, bool done) async {
  final db = ref.read(supabaseProvider);
  if (done) {
    await db.from('lesson_progress').upsert({'lesson_id': lessonId});
  } else {
    await db.from('lesson_progress').delete().eq('lesson_id', lessonId);
  }
  ref.invalidate(lessonProgressProvider);
}
