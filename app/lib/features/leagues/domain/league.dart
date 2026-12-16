/// Saison-Ligen (Stufe 3). Nur Punkte, nie Geld.
/// Punkte und Tabelle rechnet die Datenbank-Funktion `league_standings`.
library;

import 'dart:math';

enum PointsFormula {
  f1('F1-Punkte', '25-18-15-12-10-8-6-4-2-1'),
  linear('Linear', 'Letzter 1 Punkt, jeder Platz davor +1'),
  sqrt('Teilnehmer-Formel', 'Mehr Spieler am Abend = mehr Punkte');

  const PointsFormula(this.label, this.hint);
  final String label;
  final String hint;

  static PointsFormula parse(String s) =>
      values.firstWhere((v) => v.name == s, orElse: () => PointsFormula.f1);
}

DateTime _date(Object? v) => DateTime.parse('$v');
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class LeagueSeason {
  const LeagueSeason({
    required this.id,
    required this.groupId,
    required this.name,
    required this.startsOn,
    required this.endsOn,
    this.formula = PointsFormula.f1,
    this.bestOf = 0,
    this.knockoutBonus = 0,
    this.participationPoints = 0,
  });

  final String id;
  final String groupId;
  final String name;
  final DateTime startsOn;
  final DateTime endsOn;
  final PointsFormula formula;
  final int bestOf;
  final double knockoutBonus;
  final double participationPoints;

  bool isActiveOn(DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(startsOn) && !d.isAfter(endsOn);
  }

  factory LeagueSeason.fromJson(Map<String, dynamic> j) => LeagueSeason(
    id: j['id'] as String,
    groupId: j['group_id'] as String,
    name: j['name'] as String,
    startsOn: _date(j['starts_on']),
    endsOn: _date(j['ends_on']),
    formula: PointsFormula.parse('${j['formula']}'),
    bestOf: (j['best_of'] as num?)?.toInt() ?? 0,
    knockoutBonus: (j['knockout_bonus'] as num?)?.toDouble() ?? 0,
    participationPoints: (j['participation_points'] as num?)?.toDouble() ?? 0,
  );

  Map<String, dynamic> toInsertJson() => {
    'group_id': groupId,
    'name': name,
    'starts_on': isoDate(startsOn),
    'ends_on': isoDate(endsOn),
    'formula': formula.name,
    'best_of': bestOf,
    'knockout_bonus': knockoutBonus,
    'participation_points': participationPoints,
  };
}

class StandingRow {
  const StandingRow({
    required this.memberId,
    required this.name,
    required this.points,
    required this.gamesPlayed,
    required this.countedGames,
    required this.wins,
    required this.podiums,
    required this.averagePlace,
    required this.knockouts,
    required this.rank,
  });

  final String memberId;
  final String name;
  final double points;
  final int gamesPlayed;
  final int countedGames;
  final int wins;
  final int podiums;
  final double averagePlace;
  final int knockouts;
  final int rank;

  factory StandingRow.fromJson(Map<String, dynamic> j) => StandingRow(
    memberId: j['member_id'] as String,
    name: j['display_name'] as String,
    points: (j['points'] as num).toDouble(),
    gamesPlayed: (j['games_played'] as num).toInt(),
    countedGames: (j['counted_games'] as num).toInt(),
    wins: (j['wins'] as num).toInt(),
    podiums: (j['podiums'] as num).toInt(),
    averagePlace: (j['average_place'] as num).toDouble(),
    knockouts: (j['knockouts'] as num).toInt(),
    rank: (j['rank'] as num).toInt(),
  );
}

/// Punkte ohne unnötige Nachkommastelle: 25 statt 25.0, 21,5 bleibt.
String formatPoints(double p) => p == p.roundToDouble()
    ? p.toInt().toString()
    : p.toStringAsFixed(1).replaceAll('.', ',');

/// Zeilen für einen manuell eingetragenen Abend. [order] = Mitglieder-IDs in Platzreihenfolge.
List<Map<String, dynamic>> eveningRows({
  required String seasonId,
  required String eveningId,
  required DateTime playedOn,
  required List<String> order,
}) => [
  for (final (i, memberId) in order.indexed)
    {
      'season_id': seasonId,
      'source': 'manual',
      'source_id': eveningId,
      'played_on': isoDate(playedOn),
      'member_id': memberId,
      'place': i + 1,
      'entrants': order.length,
    },
];

/// Zufällige UUID v4 (ID eines Abends; alle Plätze des Abends teilen sie).
String randomUuid([Random? rng]) {
  final r = rng ?? Random.secure();
  final b = List<int>.generate(16, (_) => r.nextInt(256));
  b[6] = (b[6] & 0x0f) | 0x40;
  b[8] = (b[8] & 0x3f) | 0x80;
  final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
}
