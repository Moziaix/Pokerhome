import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pokerhome/features/blind_timer/ui/blind_timer_screen.dart';
import 'package:pokerhome/features/groups/data/groups_repository.dart';
import 'package:pokerhome/features/groups/domain/models.dart';
import 'package:pokerhome/features/home_game/data/home_game_repository.dart';
import 'package:pokerhome/features/home_game/domain/models.dart';
import 'package:pokerhome/features/home_game/ui/finish_session_screen.dart';
import 'package:pokerhome/features/lessons/data/lesson_progress_repository.dart';
import 'package:pokerhome/features/lessons/ui/lessons_screen.dart';

Widget wrap(Widget child, {List overrides = const []}) => ProviderScope(
  overrides: [...overrides],
  child: MaterialApp(home: child),
);

SessionPlayer player(String id, String name, List<int> buyIns) => SessionPlayer(
  id: 'sp-$id',
  memberId: 'm-$id',
  name: name,
  buyIns: [
    for (final (i, c) in buyIns.indexed)
      BuyIn(
        id: '$id-$i',
        kind: i == 0 ? BuyInKind.buyIn : BuyInKind.rebuy,
        cents: c,
        createdAt: DateTime(2026, 12, 16, 20, i),
      ),
  ],
);

void main() {
  setUpAll(() => initializeDateFormatting('de_AT'));

  testWidgets('Blind-Timer zeigt Level und startet', (tester) async {
    await tester.pumpWidget(wrap(const BlindTimerScreen()));
    expect(find.text('Level 1'), findsOneWidget);
    expect(find.text('15:00'), findsOneWidget);
    expect(find.text('25 / 50'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.skip_next));
    await tester.pump();
    expect(find.text('50 / 100'), findsOneWidget);
  });

  testWidgets('Lektionsliste zeigt Fortschritt', (tester) async {
    await tester.pumpWidget(
      wrap(
        const LessonsScreen(),
        overrides: [
          lessonProgressProvider.overrideWith((ref) async => {'position'}),
        ],
      ),
    );
    await tester.pump();
    expect(find.text('1 von 10 Lektionen erledigt'), findsOneWidget);
    expect(find.text('Die Handrangfolge'), findsOneWidget);
  });

  testWidgets('Abrechnung prüft Summe und zeigt Überweisungen', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    addTearDown(tester.view.resetPhysicalSize);
    final detail = SessionDetail(
      session: GameSession(
        id: 's1',
        groupId: 'g1',
        title: 'Testabend',
        playedOn: DateTime(2026, 12, 16),
        defaultBuyInCents: 2000,
        status: 'running',
      ),
      players: [
        player('a', 'Anna', [2000, 2000]),
        player('b', 'Ben', [2000]),
        player('c', 'Chris', [2000]),
      ],
    );
    await tester.pumpWidget(
      wrap(
        const FinishSessionScreen(groupId: 'g1', sessionId: 's1'),
        overrides: [
          sessionDetailProvider('s1').overrideWith((ref) async => detail),
          groupProvider('g1').overrideWith(
            (ref) async => const Group(
              id: 'g1',
              name: 'Runde',
              currency: 'EUR',
              inviteCode: 'ABC',
            ),
          ),
        ],
      ),
    );
    await tester.pump();
    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(3));
    await tester.enterText(fields.at(0), '10');
    await tester.enterText(fields.at(1), '50');
    await tester.pump();
    expect(find.text('Noch nicht alle Endstände eingetragen'), findsOneWidget);
    await tester.enterText(fields.at(2), '10');
    await tester.pump();
    expect(find.textContaining('fehlen noch'), findsOneWidget);
    await tester.enterText(fields.at(2), '20');
    await tester.pump();
    expect(find.text('Passt genau ✓'), findsOneWidget);
    expect(find.text('Anna → Ben'), findsOneWidget);
  });
}
