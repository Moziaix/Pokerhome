/// Quiz (Stufe 3): Fragen, generierte Fragen, Punkte und Lernfortschritt.
/// Regeln wie packages/stage3-core/src/quiz.
library;

import 'dart:math';

import 'hand_eval.dart';

enum QuizCategory {
  regeln('Regeln'),
  handraenge('Handränge'),
  wahrscheinlichkeit('Wahrscheinlichkeit'),
  strategie('Strategie'),
  omaha('Omaha'),
  turnier('Turnier'),
  etikette('Etikette');

  const QuizCategory(this.label);
  final String label;
}

typedef CardGroup = ({String label, List<String> cards});

class QuizQuestion {
  const QuizQuestion({
    required this.id,
    required this.category,
    required this.difficulty,
    required this.question,
    required this.options,
    required this.correctIndex,
    required this.explanation,
    this.cards = const [],
  });

  final String id;
  final QuizCategory category;

  /// 1 = leicht, 3 = schwer
  final int difficulty;
  final String question;
  final List<CardGroup> cards;
  final List<String> options;
  final int correctIndex;
  final String explanation;

  bool get generated => id.startsWith('gen-');
}

/// Lernfortschritt (Leitner-Boxen 1–5) wie in der Tabelle `quiz_progress`.
class QuizProgress {
  QuizProgress({
    Map<String, int>? boxes,
    this.totalAnswered = 0,
    this.totalCorrect = 0,
    this.bestStreak = 0,
  }) : boxes = boxes ?? {};

  final Map<String, int> boxes;
  int totalAnswered;
  int totalCorrect;
  int bestStreak;

  int boxOf(String id) => boxes[id] ?? 1;

  /// Fragen in Box 5 gelten als gelernt.
  int get learned => boxes.values.where((b) => b >= 5).length;

  factory QuizProgress.fromJson(Map<String, dynamic> j) => QuizProgress(
    boxes: {
      for (final e in (j['boxes'] as Map? ?? const {}).entries)
        '${e.key}': (e.value as num).toInt(),
    },
    totalAnswered: (j['total_answered'] as num?)?.toInt() ?? 0,
    totalCorrect: (j['total_correct'] as num?)?.toInt() ?? 0,
    bestStreak: (j['best_streak'] as num?)?.toInt() ?? 0,
  );

  Map<String, dynamic> toJson() => {
    'boxes': boxes,
    'total_answered': totalAnswered,
    'total_correct': totalCorrect,
    'best_streak': bestStreak,
  };
}

List<T> _shuffled<T>(List<T> list, Random rng) => [...list]..shuffle(rng);

/// "Wer gewinnt?" – zwei Hold'em-Hände, volles Board.
QuizQuestion generateWhoWins(int seed) {
  final rng = Random(seed);
  final deck = _shuffled(fullDeck(), rng);
  final a = deck.sublist(0, 2),
      b = deck.sublist(2, 4),
      board = deck.sublist(4, 9);
  final sa = bestHoldem([...a, ...board]).score;
  final sb = bestHoldem([...b, ...board]).score;
  final correct = sa > sb ? 0 : (sb > sa ? 1 : 2);
  final win = categoryOf(max(sa, sb)).label;
  final lose = categoryOf(min(sa, sb)).label;
  return QuizQuestion(
    id: 'gen-who-$seed',
    category: QuizCategory.handraenge,
    difficulty: 2,
    question: 'Welche Hand gewinnt?',
    cards: [
      (label: 'Spieler A', cards: a),
      (label: 'Spieler B', cards: b),
      (label: 'Board', cards: board),
    ],
    options: const ['Spieler A', 'Spieler B', 'Split Pot'],
    correctIndex: correct,
    explanation: correct == 2
        ? 'Beide haben dieselbe beste Hand ($win).'
        : 'Spieler ${correct == 0 ? 'A' : 'B'} gewinnt mit $win gegen $lose.',
  );
}

/// Pot Odds: nötige Gewinnchance für einen Call.
QuizQuestion generatePotOdds(int seed) {
  final rng = Random(seed);
  const pots = [40, 60, 80, 100, 120, 150, 200, 300];
  const fractions = [0.25, 1 / 3, 0.5, 2 / 3, 0.75, 1.0];
  final pot = pots[rng.nextInt(pots.length)];
  final bet = (pot * fractions[rng.nextInt(fractions.length)]).round();
  final need = (bet / (pot + 2 * bet) * 100).round();
  final options = <int>{need};
  for (final d in const [-10, 8, 15, -17, 20, 5]) {
    if (options.length >= 4) break;
    final v = need + d;
    if (v > 0 && v < 100) options.add(v);
  }
  final opts = _shuffled(options.toList(), rng);
  return QuizQuestion(
    id: 'gen-potodds-$seed',
    category: QuizCategory.strategie,
    difficulty: 2,
    question:
        'Im Pot liegen $pot. Dein Gegner setzt $bet. Wie viel Gewinnchance '
        'brauchst du mindestens, damit sich ein Call lohnt?',
    options: [for (final v in opts) '$v %'],
    correctIndex: opts.indexOf(need),
    explanation:
        'Du zahlst $bet, um ${pot + 2 * bet} zu gewinnen: '
        '$bet / ${pot + 2 * bet} ≈ $need %.',
  );
}

/// Omaha: "Was ist deine beste Hand?" (übt die 2+3-Regel).
QuizQuestion generateOmahaHand(int seed) {
  final rng = Random(seed);
  final deck = _shuffled(fullDeck(), rng);
  final hole = deck.sublist(0, 4), board = deck.sublist(4, 9);
  final best = bestOmaha(hole, board);
  final correct = categoryOf(best.score);
  final wrong = _shuffled(
    HandCategory.values.where((c) => c != correct).toList(),
    rng,
  ).take(3);
  final opts = _shuffled([correct, ...wrong], rng);
  return QuizQuestion(
    id: 'gen-omaha-$seed',
    category: QuizCategory.omaha,
    difficulty: 3,
    question: 'Omaha: Was ist deine beste Hand?',
    cards: [(label: 'Hand', cards: hole), (label: 'Board', cards: board)],
    options: [for (final c in opts) c.label],
    correctIndex: opts.indexOf(correct),
    explanation:
        '${correct.label} mit ${best.cards.join(' ')} '
        '(genau 2 Handkarten + 3 vom Board).',
  );
}

/// Stellt ein Quiz zusammen. Gelernte Fragen (hohe Box) kommen seltener.
List<QuizQuestion> buildQuiz({
  required List<QuizQuestion> pool,
  required int count,
  required int seed,
  Set<QuizCategory>? categories,
  int maxDifficulty = 3,
  double generatedShare = 0.3,
  QuizProgress? progress,
}) {
  final rng = Random(seed);
  bool allow(QuizCategory c) => categories == null || categories.contains(c);
  final candidates = [
    for (final q in pool)
      if (q.difficulty <= maxDifficulty && allow(q.category)) q,
  ];
  final generators = <QuizQuestion Function(int)>[
    if (allow(QuizCategory.handraenge)) generateWhoWins,
    if (allow(QuizCategory.strategie)) generatePotOdds,
    if (allow(QuizCategory.omaha) && maxDifficulty >= 3) generateOmahaHand,
  ];
  final genCount = generators.isEmpty ? 0 : (count * generatedShare).round();
  final staticCount = min(candidates.length, count - genCount);

  final weighted = [
    for (final q in candidates) (q: q, w: 6 - (progress?.boxOf(q.id) ?? 1)),
  ];
  final picked = <QuizQuestion>[];
  while (picked.length < staticCount && weighted.isNotEmpty) {
    final total = weighted.fold<int>(0, (s, x) => s + x.w);
    var r = rng.nextDouble() * total;
    var i = 0;
    while (r >= weighted[i].w) {
      r -= weighted[i].w;
      i++;
    }
    picked.add(weighted.removeAt(i).q);
  }
  for (var i = 0; generators.isNotEmpty && picked.length < count; i++) {
    picked.add(generators[i % generators.length](rng.nextInt(1 << 30)));
  }
  picked.shuffle(rng);
  return picked;
}

/// Ergebnis einer Antwort.
typedef AnswerResult = ({bool correct, int points, int streak});

/// Eine laufende Quiz-Runde: Punkte = Schwierigkeit × 10 + Zeitbonus (≤ 5) + Serienbonus (≤ 10).
class QuizRun {
  QuizRun(this.questions, this.progress);

  final List<QuizQuestion> questions;
  final QuizProgress progress;
  int index = 0;
  int score = 0;
  int correctCount = 0;
  int _streak = 0;

  QuizQuestion? get current =>
      index < questions.length ? questions[index] : null;
  bool get finished => index >= questions.length;
  int get streak => _streak;

  AnswerResult answer(int chosen, {double secondsTaken = 20}) {
    final q = current;
    if (q == null) throw StateError('Quiz ist beendet');
    final correct = chosen == q.correctIndex;
    var points = 0;
    if (correct) {
      _streak++;
      correctCount++;
      final timeBonus = ((20 - secondsTaken) / 3).round().clamp(0, 5);
      final streakBonus = min(10, (_streak - 1) * 2);
      points = q.difficulty * 10 + timeBonus + streakBonus;
    } else {
      _streak = 0;
    }
    score += points;
    progress
      ..totalAnswered += 1
      ..totalCorrect += correct ? 1 : 0
      ..bestStreak = max(progress.bestStreak, _streak);
    if (!q.generated) {
      final box = progress.boxOf(q.id);
      progress.boxes[q.id] = correct ? min(5, box + 1) : 1;
    }
    index++;
    return (correct: correct, points: points, streak: _streak);
  }
}
