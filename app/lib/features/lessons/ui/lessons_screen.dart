import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../data/lesson_progress_repository.dart';
import '../data/lessons_content.dart';

class LessonsScreen extends ConsumerWidget {
  const LessonsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final done = ref.watch(lessonProgressProvider).value ?? const <String>{};
    final theme = Theme.of(context);
    final count = lessons.where((l) => done.contains(l.id)).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Lernen')),
      body: ListView(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$count von ${lessons.length} Lektionen erledigt',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(value: count / lessons.length),
              ],
            ),
          ),
          Card(
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            color: theme.colorScheme.tertiaryContainer,
            child: ListTile(
              leading: const Icon(Icons.quiz_outlined),
              title: const Text('Poker-Quiz'),
              subtitle: const Text(
                'Regeln, Handränge, Pot Odds, Omaha – 10 Fragen mit Erklärung',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => context.go('/lessons/quiz'),
            ),
          ),
          for (final (i, l) in lessons.indexed)
            ListTile(
              leading: CircleAvatar(
                backgroundColor: done.contains(l.id)
                    ? theme.colorScheme.primary
                    : theme.colorScheme.surfaceContainerHighest,
                foregroundColor: done.contains(l.id)
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurface,
                child: done.contains(l.id)
                    ? const Icon(Icons.check)
                    : Text('${i + 1}'),
              ),
              title: Text(l.title),
              subtitle: Text('${l.level} · ${l.minutes} Min.\n${l.summary}'),
              isThreeLine: true,
              onTap: () => context.go('/lessons/${l.id}'),
            ),
        ],
      ),
    );
  }
}
