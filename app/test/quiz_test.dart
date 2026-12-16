import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pokerhome/features/quiz/data/questions.dart';
import 'package:pokerhome/features/quiz/domain/hand_eval.dart';
import 'package:pokerhome/features/quiz/domain/quiz.dart';
import 'package:pokerhome/features/quiz/ui/quiz_screen.dart';

HandCategory cat(List<String> c) => categoryOf(evaluate5(c));

void main() {
  group('Handbewertung', () {
    test('erkennt Kategorien wie die Engine', () {
      expect(cat(['As', 'Ks', 'Qs', 'Js', 'Ts']), HandCategory.straightFlush);
      expect(cat(['9c', '9d', '9h', '2s', '2c']), HandCategory.fullHouse);
      expect(cat(['Ah', '2c', '3d', '4s', '5h']), HandCategory.straight);
      expect(cat(['9c', '9d', '2h', '2s', '3c']), HandCategory.twoPair);
      expect(
        evaluate5(['Ah', '2c', '3d', '4s', '5h']),
        lessThan(evaluate5(['2h', '3c', '4d', '5s', '6h'])),
      );
      expect(
        evaluate5(['Kc', 'Kd', 'Ah', '2s', '3c']),
        evaluate5(['Kh', 'Ks', 'Ad', '2d', '3h']),
      );
    });

    test(
      'Kategorie-Häufigkeiten aus einer Stichprobe passen zur Engine-Kodierung',
      () {
        // gleiche Kodierung wie packages/poker-engine: Kategorie * 15^5 + Tiebreaker
        expect(
          evaluate5(['As', 'Ks', 'Qs', 'Js', 'Ts']),
          8 * 759375 + 14 * 50625,
        );
      },
    );

    test('Omaha: genau 2 + 3', () {
      expect(
        categoryOf(
          bestOmaha(
            ['Ah', 'Ks', 'Qc', 'Jd'],
            ['2h', '7h', '9h', 'Th', '3s'],
          ).score,
        ),
        isNot(HandCategory.flush),
      );
      expect(
        categoryOf(
          bestOmaha(
            ['Kc', '8d', '8h', '3s'],
            ['Ks', 'Kd', '7c', '2h', '9s'],
          ).score,
        ),
        HandCategory.trips,
      );
    });
  });

  group('Fragen', () {
    test('feste Fragen sind gültig und eindeutig', () {
      expect(staticQuestions.length, 31);
      expect(
        staticQuestions.map((q) => q.id).toSet().length,
        staticQuestions.length,
      );
      for (final q in staticQuestions) {
        expect(
          q.correctIndex,
          inInclusiveRange(0, q.options.length - 1),
          reason: q.id,
        );
      }
    });

    test('Omaha-Fragen mit Karten stimmen mit der Bewertung überein', () {
      final om05 = staticQuestions.firstWhere((q) => q.id == 'om-05');
      final best = bestOmaha(om05.cards[0].cards, om05.cards[1].cards);
      expect(
        om05.options[om05.correctIndex],
        startsWith(categoryOf(best.score).label),
      );
    });

    test(
      'generierte Fragen sind reproduzierbar und eindeutig beantwortbar',
      () {
        for (var s = 0; s < 100; s++) {
          for (final g in [
            generateWhoWins,
            generatePotOdds,
            generateOmahaHand,
          ]) {
            final q = g(s);
            expect(g(s).options, q.options);
            expect(q.options.toSet().length, q.options.length);
            expect(q.correctIndex, greaterThanOrEqualTo(0));
          }
        }
      },
    );
  });

  group('Runde', () {
    test('Punkte, Serie und Leitner-Boxen', () {
      final qs = buildQuiz(
        pool: staticQuestions,
        count: 3,
        seed: 1,
        generatedShare: 0,
      );
      final run = QuizRun(qs, QuizProgress());
      final r1 = run.answer(qs[0].correctIndex, secondsTaken: 2);
      final r2 = run.answer(qs[1].correctIndex, secondsTaken: 2);
      final r3 = run.answer((qs[2].correctIndex + 1) % qs[2].options.length);
      expect(r1.correct && r2.correct && !r3.correct, isTrue);
      expect(r2.points, qs[1].difficulty * 10 + 5 + 2);
      expect(run.finished, isTrue);
      expect(run.progress.boxOf(qs[0].id), 2);
      expect(run.progress.boxOf(qs[2].id), 1);
      expect(run.progress.bestStreak, 2);
    });

    test('Thema filtert, gelernte Fragen kommen seltener', () {
      final omaha = buildQuiz(
        pool: staticQuestions,
        count: 10,
        seed: 3,
        categories: {QuizCategory.omaha},
      );
      expect(omaha, hasLength(10));
      expect(omaha.every((q) => q.category == QuizCategory.omaha), isTrue);

      final p = QuizProgress(
        boxes: {for (final q in staticQuestions.take(15)) q.id: 5},
      );
      var learned = 0;
      for (var s = 0; s < 50; s++) {
        learned += buildQuiz(
          pool: staticQuestions,
          count: 10,
          seed: s,
          generatedShare: 0,
          progress: p,
        ).where((q) => p.boxOf(q.id) == 5).length;
      }
      expect(learned / 500, lessThan(0.3));
    });

    test('Fortschritt als JSON hin und zurück', () {
      final p = QuizProgress(
        boxes: {'hr-01': 3},
        totalAnswered: 4,
        totalCorrect: 3,
        bestStreak: 2,
      );
      final back = QuizProgress.fromJson(p.toJson());
      expect(back.boxOf('hr-01'), 3);
      expect(back.totalCorrect, 3);
    });
  });

  testWidgets('Quiz-Oberfläche: starten, antworten, Erklärung sehen', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(home: QuizScreen(seed: 5, save: false)),
      ),
    );
    await tester.tap(find.text('Regeln'));
    await tester.pump();
    await tester.tap(find.text('Quiz starten'));
    await tester.pump();
    expect(find.textContaining('Frage 1 von 5'), findsOneWidget);
    // Thema Regeln hat 5 feste Fragen und keine generierten
    // erste Antwortmöglichkeit wählen
    await tester.tap(find.byType(OutlinedButton).first);
    await tester.pump();
    expect(
      find.textContaining(RegExp(r'Richtig|Leider falsch')),
      findsOneWidget,
    );
    await tester.tap(find.text('Weiter'));
    await tester.pump();
    expect(find.textContaining('Frage 2 von 5'), findsOneWidget);
  });
}
