/// Kleine Handbewertung für generierte Quiz-Fragen (gleiche Regeln wie
/// packages/poker-engine/src/evaluator.ts). Am Online-Tisch entscheidet immer der Server.
library;

const _ranks = '23456789TJQKA';
const _suits = 'shdc';

enum HandCategory {
  highCard('Höchste Karte'),
  onePair('Ein Paar'),
  twoPair('Zwei Paare'),
  trips('Drilling'),
  straight('Straße'),
  flush('Flush'),
  fullHouse('Full House'),
  quads('Vierling'),
  straightFlush('Straight Flush');

  const HandCategory(this.label);
  final String label;
}

int rankOf(String card) => _ranks.indexOf(card[0]) + 2;

List<String> fullDeck() => [
  for (final r in _ranks.split(''))
    for (final s in _suits.split('')) '$r$s',
];

const _base = 15;
final _categoryFactor = _pow(_base, 5);
int _pow(int b, int e) => e == 0 ? 1 : b * _pow(b, e - 1);

HandCategory categoryOf(int score) =>
    HandCategory.values[score ~/ _categoryFactor];

int _encode(HandCategory c, List<int> tiebreak) {
  var v = 0;
  for (var i = 0; i < 5; i++) {
    v = v * _base + (i < tiebreak.length ? tiebreak[i] : 0);
  }
  return c.index * _categoryFactor + v;
}

/// Bewertet genau 5 Karten. Höher = besser, gleich = Split.
int evaluate5(List<String> cards) {
  assert(cards.length == 5);
  final ranks = cards.map(rankOf).toList()..sort((a, b) => b - a);
  final flush = cards.every((c) => c[1] == cards[0][1]);
  final unique = ranks.toSet().toList()..sort((a, b) => b - a);
  var straightHigh = 0;
  if (unique.length == 5) {
    if (unique[0] - unique[4] == 4) {
      straightHigh = unique[0];
    } else if (unique[0] == 14 && unique[1] == 5) {
      straightHigh = 5;
    }
  }
  final counts = <int, int>{};
  for (final r in ranks) {
    counts[r] = (counts[r] ?? 0) + 1;
  }
  final groups = counts.entries.toList()
    ..sort((a, b) => b.value != a.value ? b.value - a.value : b.key - a.key);
  final byGroup = [for (final g in groups) g.key];
  final shape = groups.map((g) => g.value).join();

  if (straightHigh > 0 && flush) {
    return _encode(HandCategory.straightFlush, [straightHigh]);
  }
  if (shape == '41') return _encode(HandCategory.quads, byGroup);
  if (shape == '32') return _encode(HandCategory.fullHouse, byGroup);
  if (flush) return _encode(HandCategory.flush, ranks);
  if (straightHigh > 0) return _encode(HandCategory.straight, [straightHigh]);
  if (shape == '311') return _encode(HandCategory.trips, byGroup);
  if (shape == '221') return _encode(HandCategory.twoPair, byGroup);
  if (shape == '2111') return _encode(HandCategory.onePair, byGroup);
  return _encode(HandCategory.highCard, ranks);
}

Iterable<List<T>> combinations<T>(List<T> items, int k) sync* {
  if (k == 0) {
    yield [];
    return;
  }
  for (var i = 0; i <= items.length - k; i++) {
    for (final rest in combinations(items.sublist(i + 1), k - 1)) {
      yield [items[i], ...rest];
    }
  }
}

/// Beste Hold'em-Hand aus 5–7 Karten.
({int score, List<String> cards}) bestHoldem(List<String> cards) {
  var best = (score: -1, cards: <String>[]);
  for (final c in combinations(cards, 5)) {
    final s = evaluate5(c);
    if (s > best.score) best = (score: s, cards: c);
  }
  return best;
}

/// Beste Omaha-Hand: genau 2 Hand- und genau 3 Boardkarten.
({int score, List<String> cards}) bestOmaha(
  List<String> hole,
  List<String> board,
) {
  var best = (score: -1, cards: <String>[]);
  for (final h in combinations(hole, 2)) {
    for (final b in combinations(board, 3)) {
      final c = [...h, ...b];
      final s = evaluate5(c);
      if (s > best.score) best = (score: s, cards: c);
    }
  }
  return best;
}
