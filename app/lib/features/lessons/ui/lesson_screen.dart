import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';
import '../data/lesson_progress_repository.dart';
import '../data/lessons_content.dart';

class LessonScreen extends ConsumerWidget {
  const LessonScreen({super.key, required this.lessonId});

  final String lessonId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lesson = lessonById(lessonId);
    if (lesson == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('Lektion nicht gefunden')),
      );
    }
    final done =
        ref.watch(lessonProgressProvider).value?.contains(lesson.id) ?? false;
    final index = lessons.indexOf(lesson);
    final next = index + 1 < lessons.length ? lessons[index + 1] : null;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: Text(lesson.title)),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          Text(
            '${lesson.level} · ${lesson.minutes} Min.',
            style: theme.textTheme.labelLarge,
          ),
          const SizedBox(height: 8),
          Text(lesson.summary, style: theme.textTheme.titleMedium),
          for (final s in lesson.sections) ...[
            const SizedBox(height: 24),
            Text(s.heading, style: theme.textTheme.titleLarge),
            const SizedBox(height: 8),
            ..._body(s.body.trim(), theme),
          ],
          const SizedBox(height: 24),
          Card(
            color: theme.colorScheme.primaryContainer,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Merke dir',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: theme.colorScheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(height: 8),
                  for (final t in lesson.takeaways)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '✓  $t',
                        style: TextStyle(
                          color: theme.colorScheme.onPrimaryContainer,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            onPressed: () async {
              await runGuarded(
                context,
                () => setLessonDone(ref, lesson.id, !done),
              );
              if (!done && next != null && context.mounted) {
                context.pushReplacement('/lessons/${next.id}');
              }
            },
            icon: Icon(done ? Icons.undo : Icons.check),
            label: Text(
              done
                  ? 'Als nicht erledigt markieren'
                  : next == null
                  ? 'Erledigt'
                  : 'Erledigt, weiter zu „${next.title}“',
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _body(String text, ThemeData theme) {
    final widgets = <Widget>[];
    for (final para in text.split('\n\n')) {
      final lines = para.split('\n');
      for (final line in lines) {
        if (line.startsWith('• ')) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(left: 8, bottom: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('•  '),
                  Expanded(
                    child: Text(
                      line.substring(2),
                      style: theme.textTheme.bodyLarge,
                    ),
                  ),
                ],
              ),
            ),
          );
        } else if (line.trim().isNotEmpty) {
          widgets.add(
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(line, style: theme.textTheme.bodyLarge),
            ),
          );
        }
      }
      widgets.add(const SizedBox(height: 8));
    }
    return widgets;
  }
}
