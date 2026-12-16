import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/widgets.dart';
import '../../online_table/ui/playing_card.dart';
import '../data/questions.dart';
import '../data/quiz_repository.dart';
import '../domain/quiz.dart';

/// Poker-Quiz (Stufe 3): Start, Fragen mit Erklärung, Ergebnis.
class QuizScreen extends ConsumerStatefulWidget {
  const QuizScreen({super.key, this.seed, this.save = true});

  /// Fester Zufallswert (für Tests).
  final int? seed;

  /// Ergebnis in Supabase speichern (in Tests aus).
  final bool save;

  @override
  ConsumerState<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends ConsumerState<QuizScreen> {
  QuizCategory? _category;
  QuizRun? _run;
  int? _chosen;
  DateTime _shownAt = DateTime.now();
  AnswerResult? _last;
  bool _saved = false;

  void _start(QuizProgress progress) {
    final seed = widget.seed ?? Random().nextInt(1 << 30);
    final questions = buildQuiz(
      pool: staticQuestions,
      count: 10,
      seed: seed,
      categories: _category == null ? null : {_category!},
      progress: progress,
    );
    setState(() {
      _run = QuizRun(questions, progress);
      _chosen = null;
      _last = null;
      _saved = false;
      _shownAt = DateTime.now();
    });
  }

  void _answer(int i) {
    final run = _run!;
    final secs = DateTime.now().difference(_shownAt).inMilliseconds / 1000;
    setState(() {
      _chosen = i;
      _last = run.answer(i, secondsTaken: secs);
    });
  }

  void _next() {
    setState(() {
      _chosen = null;
      _last = null;
      _shownAt = DateTime.now();
    });
    final run = _run!;
    if (run.finished && widget.save && !_saved) {
      _saved = true;
      saveQuizRun(ref, run).catchError((Object e) {
        if (mounted) {
          showSnack(context, 'Speichern fehlgeschlagen: ${friendlyError(e)}');
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final run = _run;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Poker-Quiz'),
        actions: [
          if (run != null && !run.finished)
            Center(
              child: Padding(
                padding: const EdgeInsets.only(right: 16),
                child: Text('${run.score} Punkte'),
              ),
            ),
        ],
      ),
      body: run == null
          ? _startView()
          : run.finished && _chosen == null
          ? _resultView(run)
          : _questionView(run),
    );
  }

  Widget _startView() {
    final progress = widget.save
        ? ref.watch(quizProgressProvider)
        : AsyncValue.data(QuizProgress());
    final theme = Theme.of(context);
    return AsyncView(
      value: progress,
      onRetry: () => ref.invalidate(quizProgressProvider),
      data: (p) => ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            '10 Fragen, mit Erklärung nach jeder Antwort.',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (p.totalAnswered > 0)
            Text(
              '${p.totalAnswered} Fragen beantwortet, '
              '${(100 * p.totalCorrect / p.totalAnswered).round()} % richtig · '
              'beste Serie ${p.bestStreak} · '
              '${p.learned} von ${staticQuestions.length} Fragen sitzen',
            ),
          const SizedBox(height: 16),
          Text('Thema', style: theme.textTheme.labelLarge),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label: const Text('Alles'),
                selected: _category == null,
                onSelected: (_) => setState(() => _category = null),
              ),
              for (final c in QuizCategory.values)
                ChoiceChip(
                  label: Text(c.label),
                  selected: _category == c,
                  onSelected: (_) => setState(() => _category = c),
                ),
            ],
          ),
          const SizedBox(height: 24),
          FilledButton.icon(
            icon: const Icon(Icons.play_arrow),
            label: const Text('Quiz starten'),
            onPressed: () => _start(p),
          ),
        ],
      ),
    );
  }

  Widget _questionView(QuizRun run) {
    // Nach der letzten Antwort steht index schon hinter der Frage
    final q = run.questions[_chosen == null ? run.index : run.index - 1];
    final theme = Theme.of(context);
    final answered = _chosen != null;
    final scheme = theme.colorScheme;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Frage ${run.questions.indexOf(q) + 1} von ${run.questions.length} · ${q.category.label}',
          style: theme.textTheme.labelLarge,
        ),
        LinearProgressIndicator(
          value:
              (run.questions.indexOf(q) + (answered ? 1 : 0)) /
              run.questions.length,
        ),
        const SizedBox(height: 16),
        Text(q.question, style: theme.textTheme.titleLarge),
        for (final g in q.cards) ...[
          const SizedBox(height: 8),
          Text(g.label, style: theme.textTheme.labelMedium),
          Wrap(
            children: [
              for (final c in g.cards) PlayingCard(card: c, size: 0.9),
            ],
          ),
        ],
        const SizedBox(height: 16),
        for (final (i, o) in q.options.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                alignment: Alignment.centerLeft,
                padding: const EdgeInsets.all(14),
                backgroundColor: !answered
                    ? null
                    : i == q.correctIndex
                    ? scheme.primaryContainer
                    : i == _chosen
                    ? scheme.errorContainer
                    : null,
              ),
              onPressed: answered ? null : () => _answer(i),
              child: Text(o),
            ),
          ),
        if (answered) ...[
          const SizedBox(height: 8),
          Text(
            _last!.correct
                ? 'Richtig! +${_last!.points} Punkte'
                      '${_last!.streak > 1 ? ' (Serie ${_last!.streak})' : ''}'
                : 'Leider falsch.',
            style: theme.textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(q.explanation),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _next,
            child: Text(run.finished ? 'Ergebnis' : 'Weiter'),
          ),
        ],
      ],
    );
  }

  Widget _resultView(QuizRun run) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          '${run.score} Punkte',
          style: theme.textTheme.displaySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        Text(
          '${run.correctCount} von ${run.questions.length} richtig',
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        FilledButton.icon(
          icon: const Icon(Icons.refresh),
          label: const Text('Nochmal'),
          onPressed: () => _start(run.progress),
        ),
        TextButton(
          onPressed: () => setState(() => _run = null),
          child: const Text('Anderes Thema'),
        ),
      ],
    );
  }
}
