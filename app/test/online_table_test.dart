import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pokerhome/features/online_table/data/table_connection.dart';
import 'package:pokerhome/features/online_table/domain/bet_sizing.dart';
import 'package:pokerhome/features/online_table/domain/format.dart';
import 'package:pokerhome/features/online_table/domain/models.dart';
import 'package:pokerhome/features/online_table/state/table_controller.dart';
import 'package:pokerhome/features/online_table/ui/hand_history_screen.dart';
import 'package:pokerhome/features/online_table/ui/table_view.dart';

/// Server-Zustand, wie ihn der Colyseus-Raum liefert (siehe server/src/state.ts).
Map<String, dynamic> snapshotJson({
  int toActSeat = 0,
  String street = 'preflop',
  List<String> board = const [],
}) => {
  'groupId': '',
  'maxSeats': 6,
  'smallBlind': 5,
  'bigBlind': 10,
  'ante': 0,
  'startingStack': 1000,
  'turnSeconds': 30,
  'handNumber': 3,
  'street': street,
  'board': board,
  'pot': 15,
  'currentBet': 10,
  'buttonSeat': 0,
  'toActSeat': toActSeat,
  'turnDeadline': 0.0,
  'lastHandSummary': '',
  'players': {
    'me': {
      'playerId': 'me',
      'name': 'Moritz',
      'seat': 0,
      'stack': 995,
      'bet': 5,
      'inHand': true,
      'folded': false,
      'allIn': false,
      'sittingOut': false,
      'connected': true,
      'lastAction': '',
      'shownCards': <String>[],
    },
    'anna': {
      'playerId': 'anna',
      'name': 'Anna',
      'seat': 1,
      'stack': 990,
      'bet': 10,
      'inHand': true,
      'folded': false,
      'allIn': false,
      'sittingOut': false,
      'connected': true,
      'lastAction': 'raise 10',
      'shownCards': <String>[],
    },
  },
};

const handJson = {
  'handId': 'h1',
  'handNumber': 7,
  'endedAt': '2026-12-16T20:00:00.000Z',
  'smallBlind': 5,
  'bigBlind': 10,
  'board': ['2s', '7h', '9c', 'Jd', '3s'],
  'players': [
    {
      'playerId': 'me',
      'name': 'Moritz',
      'seat': 0,
      'holeCards': ['As', 'Ad'],
      'net': 10,
    },
    {
      'playerId': 'anna',
      'name': 'Anna',
      'seat': 1,
      'holeCards': <String>[],
      'net': -10,
    },
  ],
  'actions': [
    {
      'street': 'preflop',
      'playerId': 'me',
      'type': 'smallBlind',
      'amount': 5,
      'betTo': 5,
    },
    {
      'street': 'preflop',
      'playerId': 'anna',
      'type': 'bigBlind',
      'amount': 10,
      'betTo': 10,
    },
    {
      'street': 'preflop',
      'playerId': 'me',
      'type': 'raise',
      'amount': 25,
      'betTo': 30,
    },
    {
      'street': 'preflop',
      'playerId': 'anna',
      'type': 'fold',
      'amount': 0,
      'betTo': 10,
    },
    {
      'street': 'preflop',
      'playerId': 'me',
      'type': 'uncalled',
      'amount': 20,
      'betTo': 0,
    },
  ],
  'pots': [
    {
      'index': 0,
      'amount': 20,
      'winners': [
        {'seat': 0, 'playerId': 'me', 'amount': 20},
      ],
    },
  ],
  'showdown': <Map>[],
};

class FakeConnection implements TableConnection {
  final snaps = StreamController<TableSnapshot>.broadcast();
  final msgs = StreamController<ServerMessage>.broadcast();
  final sent = <(String, Object?)>[];
  final _closed = Completer<void>();

  @override
  Stream<TableSnapshot> get snapshots => snaps.stream;
  @override
  Stream<ServerMessage> get messages => msgs.stream;
  @override
  Future<void> get closed => _closed.future;
  @override
  void send(String type, [Object? data]) => sent.add((type, data));
  @override
  Future<void> leave() async {
    if (!_closed.isCompleted) _closed.complete();
  }
}

const legalJson = {
  'canCheck': false,
  'callAmount': 5,
  'isBet': false,
  'canRaise': true,
  'minRaiseTo': 20,
  'maxRaiseTo': 1000,
};

void main() {
  setUpAll(() => initializeDateFormatting('de_AT'));

  group('Modelle', () {
    test('Tischzustand wird gelesen und nach Platz sortiert', () {
      final s = TableSnapshot.fromJson(snapshotJson(toActSeat: 1));
      expect(s.players.map((p) => p.name), ['Moritz', 'Anna']);
      expect(s.street, Street.preflop);
      expect(s.playerToAct!.name, 'Anna');
      expect(s.turnDeadline, isNull);
    });

    test('Handverlauf wird gelesen', () {
      final h = HandRecord.fromJson(handJson);
      expect(h.totalPot, 20);
      expect(h.player('me')!.holeCards, ['As', 'Ad']);
      expect(describeAction(h.actions[2], 'Moritz'), 'Moritz erhöht auf 30');
      expect(
        describeAction(h.actions[4], 'Moritz'),
        '20 gehen an Moritz zurück',
      );
    });

    test('Statistik-Zeilen pro Gruppe werden pro Spieler zusammengefasst', () {
      Map<String, dynamic> row(String g, int hands, double vpip, int net) => {
        'user_id': 'u1',
        'group_id': g,
        'display_name': 'Moritz',
        'hands_played': hands,
        'hands_won': 1,
        'vpip_pct': vpip,
        'pfr_pct': 10.0,
        'showdowns': 1,
        'showdowns_won': 0,
        'net_chips': net,
        'biggest_pot_won_chips': net.abs(),
      };
      final merged = OnlineStats.mergeByUser([
        OnlineStats.fromJson(row('a', 10, 20, 100)),
        OnlineStats.fromJson(row('b', 30, 40, -40)),
      ]);
      expect(merged, hasLength(1));
      expect(merged.first.handsPlayed, 40);
      expect(merged.first.vpipPct, 35);
      expect(merged.first.netChips, 60);
      expect(merged.first.biggestPotWonChips, 100);
    });

    test('Karten und Chips werden lesbar formatiert', () {
      expect(cardLabel('Td'), '10♦');
      expect(cardLabel('As'), 'A♠');
      expect(isRedCard('Kh'), isTrue);
      expect(formatChips(1250), '1.250');
      expect(formatChips(30, signed: true), '+30');
      expect(seatActionLabel('raise 40'), 'Raise 40');
    });
  });

  group('Einsatzgrößen', () {
    test('Schnellwahl ist auf Min/Max begrenzt und ohne Doppelte', () {
      final legal = LegalActions.fromJson(legalJson);
      final p = betPresets(legal, pot: 15, myBet: 5);
      // Call auf 10, Pot danach 20: ½ Pot = 20 (= Min, fällt weg), Pot = 30
      expect(p.map((x) => x.label), ['Min', 'Pot', 'All-in']);
      expect(p.map((x) => x.amount), [20, 30, 1000]);
    });

    test('Betrag am Maximum wird zu All-in', () {
      final legal = LegalActions.fromJson(legalJson);
      expect(actionForAmount(legal, 1000).type, ActionType.allin);
      expect(actionForAmount(legal, 40).toJson(), {
        'type': 'raise',
        'amount': 40,
      });
    });
  });

  group('Controller', () {
    test('verarbeitet Karten, Zug und Handende', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final fake = FakeConnection();
      final ctrl = container.read(onlineTableProvider.notifier);
      ctrl.attach(fake, myPlayerId: 'me');

      fake.msgs.add((type: 'holeCards', data: ['As', 'Kd']));
      fake.msgs.add((type: 'yourTurn', data: legalJson));
      fake.snaps.add(TableSnapshot.fromJson(snapshotJson(toActSeat: 0)));
      await pumpEventQueue();
      var st = container.read(onlineTableProvider);
      expect(st.myCards, ['As', 'Kd']);
      expect(st.myTurn, isTrue);

      ctrl.act(const PlayerAction(ActionType.call));
      expect(fake.sent.single.$1, 'action');
      expect(fake.sent.single.$2, {'type': 'call'});
      expect(container.read(onlineTableProvider).myTurn, isFalse);

      fake.msgs.add((type: 'handEnded', data: handJson));
      fake.msgs.add((type: 'error', data: {'message': 'Du bist nicht am Zug'}));
      await pumpEventQueue();
      st = container.read(onlineTableProvider);
      expect(st.myCards, isEmpty);
      expect(st.handsThisSession.single.handNumber, 7);
      expect(st.error, 'Du bist nicht am Zug');

      await ctrl.leave();
      expect(
        container.read(onlineTableProvider).status,
        ConnectionStatus.disconnected,
      );
    });

    test(
      'Zug endet, wenn der Server einen anderen Spieler am Zug meldet',
      () async {
        final container = ProviderContainer();
        addTearDown(container.dispose);
        final fake = FakeConnection();
        container
            .read(onlineTableProvider.notifier)
            .attach(fake, myPlayerId: 'me');
        fake.msgs.add((type: 'yourTurn', data: legalJson));
        fake.snaps.add(TableSnapshot.fromJson(snapshotJson(toActSeat: 1)));
        await pumpEventQueue();
        expect(container.read(onlineTableProvider).legal, isNull);
      },
    );
  });

  group('Oberfläche', () {
    testWidgets('Tisch zeigt eigene Karten, Gegner und Aktionen', (
      tester,
    ) async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final fake = FakeConnection();
      container
          .read(onlineTableProvider.notifier)
          .attach(fake, myPlayerId: 'me');
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: TableView())),
        ),
      );
      fake.msgs.add((type: 'holeCards', data: ['As', 'Kd']));
      fake.msgs.add((type: 'yourTurn', data: legalJson));
      fake.snaps.add(
        TableSnapshot.fromJson(snapshotJson(toActSeat: 0, board: [])),
      );
      await tester.pump();
      await tester.pump();

      expect(find.text('A♠'), findsOneWidget);
      expect(find.text('K♦'), findsOneWidget);
      expect(find.text('Anna'), findsOneWidget);
      expect(find.text('Pot 15'), findsOneWidget);
      expect(find.text('Call 5'), findsOneWidget);

      await tester.tap(find.text('Fold'));
      await tester.pump();
      expect(fake.sent.single.$1, 'action');
      expect(fake.sent.single.$2, {'type': 'fold'});
      expect(find.text('Call 5'), findsNothing);
      await container.read(onlineTableProvider.notifier).leave();
      await tester.pumpWidget(const SizedBox());
    });

    testWidgets('Handverlauf zeigt Aktionen und Bilanz', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: HandTile(hand: HandRecord.fromJson(handJson), myId: 'me'),
          ),
        ),
      );
      expect(find.text('+10'), findsOneWidget);
      await tester.tap(find.textContaining('Hand #7'));
      await tester.pumpAndSettle();
      expect(find.text('Moritz erhöht auf 30'), findsOneWidget);
      expect(find.text('Anna foldet'), findsOneWidget);
    });
  });
}
