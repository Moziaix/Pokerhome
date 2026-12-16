import 'dart:math';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pokerhome/features/leagues/data/league_repository.dart';
import 'package:pokerhome/features/leagues/domain/league.dart';
import 'package:pokerhome/features/leagues/ui/league_tab.dart';

void main() {
  test('Saison wird gelesen und geschrieben', () {
    final s = LeagueSeason.fromJson({
      'id': 's1',
      'group_id': 'g1',
      'name': 'Saison 2027',
      'starts_on': '2027-01-01',
      'ends_on': '2027-12-31',
      'formula': 'sqrt',
      'best_of': 8,
      'knockout_bonus': 1,
      'participation_points': 0,
    });
    expect(s.formula, PointsFormula.sqrt);
    expect(s.isActiveOn(DateTime(2027, 12, 31, 23)), isTrue);
    expect(s.isActiveOn(DateTime(2028, 1, 1)), isFalse);
    expect(s.toInsertJson()['starts_on'], '2027-01-01');
    expect(s.toInsertJson()['best_of'], 8);
  });

  test('Abend: Plätze in Reihenfolge, gemeinsame Abend-ID', () {
    final rows = eveningRows(
      seasonId: 's1',
      eveningId: 'e1',
      playedOn: DateTime(2027, 3, 5),
      order: ['m3', 'm1', 'm2'],
    );
    expect(rows.map((r) => r['member_id']), ['m3', 'm1', 'm2']);
    expect(rows.map((r) => r['place']), [1, 2, 3]);
    expect(
      rows.every(
        (r) =>
            r['entrants'] == 3 &&
            r['source_id'] == 'e1' &&
            r['source'] == 'manual',
      ),
      isTrue,
    );
    expect(rows.first['played_on'], '2027-03-05');
  });

  test('UUID und Punkte-Format', () {
    final id = randomUuid(Random(1));
    expect(
      RegExp(
        r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
      ).hasMatch(id),
      isTrue,
    );
    expect(formatPoints(25), '25');
    expect(formatPoints(21.5), '21,5');
  });

  testWidgets('Tabelle zeigt Rang, Name und Punkte', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          standingsProvider('s1').overrideWith(
            (ref) async => [
              StandingRow.fromJson({
                'member_id': 'a',
                'display_name': 'Gina',
                'points': 68.0,
                'games_played': 3,
                'counted_games': 3,
                'wins': 2,
                'podiums': 3,
                'average_place': 1.33,
                'knockouts': 0,
                'rank': 1,
              }),
              StandingRow.fromJson({
                'member_id': 'b',
                'display_name': 'Hans',
                'points': 21.5,
                'games_played': 1,
                'counted_games': 1,
                'wins': 0,
                'podiums': 1,
                'average_place': 2,
                'knockouts': 2,
                'rank': 2,
              }),
            ],
          ),
        ],
        child: const MaterialApp(
          home: Scaffold(body: StandingsTable(seasonId: 's1')),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('Gina'), findsOneWidget);
    expect(find.text('68 P.'), findsOneWidget);
    expect(find.text('21,5 P.'), findsOneWidget);
    expect(find.textContaining('2 KOs'), findsOneWidget);
  });
}
