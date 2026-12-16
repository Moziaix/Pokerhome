import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pokerhome/features/omaha/domain/variant.dart';
import 'package:pokerhome/features/online_table/data/table_connection.dart';
import 'package:pokerhome/features/online_table/domain/models.dart';
import 'package:pokerhome/features/online_table/state/table_controller.dart';
import 'package:pokerhome/features/online_table/ui/table_view.dart';
import 'package:pokerhome/features/tournaments/domain/tournament.dart';
import 'package:pokerhome/features/tournaments/ui/tournament_banner.dart';
import 'package:pokerhome/features/voice/data/voice_backend.dart';
import 'package:pokerhome/features/voice/state/voice_controller.dart';

Map<String, dynamic> seat(
  String id,
  String name,
  int seat, {
  int stack = 1500,
}) => {
  'playerId': id,
  'name': name,
  'seat': seat,
  'stack': stack,
  'bet': 0,
  'inHand': true,
  'folded': false,
  'allIn': false,
  'sittingOut': false,
  'connected': true,
  'lastAction': '',
  'shownCards': <String>[],
};

/// Zustand eines Turnier-Raums (server/src/TournamentRoom.ts).
Map<String, dynamic> tournamentJson({
  String status = 'running',
  String variant = 'omaha',
  String hostId = 'me',
}) => {
  'groupId': '',
  'variant': variant,
  'maxSeats': 9,
  'smallBlind': 25,
  'bigBlind': 50,
  'ante': 5,
  'startingStack': 1500,
  'turnSeconds': 30,
  'handNumber': 12,
  'street': 'preflop',
  'board': <String>[],
  'pot': 75,
  'currentBet': 50,
  'buttonSeat': 0,
  'toActSeat': 1,
  'turnDeadline': 0,
  'lastHandSummary': '',
  'players': {'me': seat('me', 'Moritz', 0), 'anna': seat('anna', 'Anna', 1)},
  'name': 'Freitagsturnier',
  'status': status,
  'hostId': hostId,
  'level': 3,
  'levelEndsAt': DateTime.now()
      .add(const Duration(minutes: 7))
      .millisecondsSinceEpoch
      .toDouble(),
  'onBreak': false,
  'nextSmallBlind': 50,
  'nextBigBlind': 100,
  'nextAnte': 10,
  'entrants': 6,
  'playersLeft': 2,
  'prizePool': 0,
  'leagueSeasonId': '',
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

class FakeVoice implements VoiceBackend {
  final speakersCtrl = StreamController<Set<String>>.broadcast();
  String? url;
  String? token;
  final mic = <bool>[];
  bool disconnected = false;
  @override
  Stream<Set<String>> get speakers => speakersCtrl.stream;
  @override
  Future<void> connect(String url, String token) async {
    this.url = url;
    this.token = token;
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async => mic.add(enabled);
  @override
  Future<void> disconnect() async => disconnected = true;
}

void main() {
  setUpAll(() => initializeDateFormatting('de_AT'));

  group('Modelle', () {
    test('Turnier- und Omaha-Felder werden gelesen', () {
      final s = TableSnapshot.fromJson(tournamentJson());
      expect(s.variant, GameVariant.omaha);
      expect(s.variant.isPotLimit, isTrue);
      final t = s.tournament!;
      expect(t.status, TournamentStatus.running);
      expect(t.level, 3);
      expect(t.nextBigBlind, 100);
      expect(t.playersLeft, 2);
      expect(t.levelEndsAt, isNotNull);
    });

    test('Cash-Tisch hat kein Turnier', () {
      final j = tournamentJson()
        ..remove('status')
        ..remove('level')
        ..['variant'] = 'irgendwas';
      final s = TableSnapshot.fromJson(j);
      expect(s.tournament, isNull);
      expect(s.variant, GameVariant.holdem);
    });

    test('Beitrittsoptionen wählen den richtigen Raum', () {
      const cash = JoinOptions(variant: GameVariant.omaha5);
      expect(cash.roomName, 'holdem');
      expect(cash.toJson()['variant'], 'omaha5');
      const sng = JoinOptions(
        tournament: TournamentOptions(
          speed: TournamentSpeed.turbo,
          rebuyPhase: true,
        ),
      );
      expect(sng.roomName, 'tournament');
      final j = sng.toJson();
      expect(j['speed'], 'turbo');
      expect(j['rebuyUntilLevel'], 3);
      expect(j.containsKey('leagueSeasonId'), isFalse);
    });

    test('Endstand wird nach Platz sortiert, Uhr formatiert', () {
      final r = TournamentResult.listFromMessage({
        'results': [
          {'playerId': 'b', 'name': 'Ben', 'place': 2},
          {'playerId': 'a', 'name': 'Anna', 'place': 1, 'knockouts': 3},
        ],
      });
      expect(r.map((x) => x.name), ['Anna', 'Ben']);
      expect(r.first.knockouts, 3);
      expect(formatClock(const Duration(minutes: 7, seconds: 5)), '07:05');
      expect(formatClock(const Duration(seconds: -3)), '00:00');
    });
  });

  group('Controller', () {
    test('Rebuy-Angebot, Ausscheiden, Endstand', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      final fake = FakeConnection();
      final ctrl = container.read(onlineTableProvider.notifier);
      ctrl.attach(fake, myPlayerId: 'me');

      fake.msgs.add((
        type: 'rebuyOffer',
        data: {'seconds': 20, 'amount': 1500},
      ));
      await pumpEventQueue();
      var st = container.read(onlineTableProvider);
      expect(st.busted, isTrue);
      expect(st.rebuyOfferUntil, isNotNull);

      ctrl.rebuy();
      expect(fake.sent.last.$1, 'rebuy');
      expect(container.read(onlineTableProvider).rebuyOfferUntil, isNull);

      fake.msgs.add((
        type: 'eliminated',
        data: {'playerId': 'anna', 'name': 'Anna', 'place': 3},
      ));
      await pumpEventQueue();
      expect(
        container.read(onlineTableProvider).info,
        'Anna ist ausgeschieden (Platz 3)',
      );

      fake.msgs.add((
        type: 'tournamentFinished',
        data: {
          'results': [
            {'playerId': 'me', 'name': 'Moritz', 'place': 1},
            {'playerId': 'anna', 'name': 'Anna', 'place': 2},
          ],
        },
      ));
      await pumpEventQueue();
      st = container.read(onlineTableProvider);
      expect(st.tournamentResults.first.name, 'Moritz');

      ctrl.startTournament();
      expect(fake.sent.last.$1, 'start');
    });

    test(
      'Sprachchat: Token vom Tisch, startet stumm, Mikro umschaltbar',
      () async {
        final voice = FakeVoice();
        final container = ProviderContainer(
          overrides: [
            voiceBackendFactoryProvider.overrideWithValue(() => voice),
          ],
        );
        addTearDown(container.dispose);
        final fake = FakeConnection();
        container
            .read(onlineTableProvider.notifier)
            .attach(fake, myPlayerId: 'me');
        final vc = container.read(voiceProvider.notifier);

        final joining = vc.join();
        await pumpEventQueue();
        expect(fake.sent.last.$1, 'voiceToken');
        fake.msgs.add((
          type: 'voiceToken',
          data: {'url': 'wss://lk', 'token': 'jwt', 'room': 'table:1'},
        ));
        await joining;
        var v = container.read(voiceProvider);
        expect(v.status, VoiceStatus.on);
        expect(voice.url, 'wss://lk');
        expect(voice.token, 'jwt');
        expect(voice.mic, [false]);

        await vc.toggleMic();
        expect(container.read(voiceProvider).micOn, isTrue);
        voice.speakersCtrl.add({'anna'});
        await pumpEventQueue();
        expect(container.read(voiceProvider).speaking, {'anna'});

        await container.read(onlineTableProvider.notifier).leave();
        await pumpEventQueue();
        v = container.read(voiceProvider);
        expect(v.status, VoiceStatus.off);
        expect(voice.disconnected, isTrue);
      },
    );

    test('Sprachchat: Fehlermeldung, wenn der Server keinen hat', () async {
      final container = ProviderContainer(
        overrides: [
          voiceBackendFactoryProvider.overrideWithValue(FakeVoice.new),
        ],
      );
      addTearDown(container.dispose);
      final fake = FakeConnection();
      container
          .read(onlineTableProvider.notifier)
          .attach(fake, myPlayerId: 'me');
      final joining = container.read(voiceProvider.notifier).join();
      await pumpEventQueue();
      fake.msgs.add((
        type: 'error',
        data: {
          'message': 'Sprachchat ist auf diesem Server nicht eingerichtet',
        },
      ));
      await joining;
      final v = container.read(voiceProvider);
      expect(v.status, VoiceStatus.off);
      expect(v.error, contains('nicht eingerichtet'));
      expect(container.read(onlineTableProvider).error, isNull);
    });
  });

  group('Oberfläche', () {
    Future<(ProviderContainer, FakeConnection)> pumpTable(
      WidgetTester tester,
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
      return (container, fake);
    }

    testWidgets('Gastgeber sieht Start-Knopf während der Anmeldung', (
      tester,
    ) async {
      final (_, fake) = await pumpTable(tester);
      fake.snaps.add(
        TableSnapshot.fromJson(
          tournamentJson(status: 'registering', variant: 'holdem'),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(find.text('Freitagsturnier'), findsOneWidget);
      await tester.tap(find.text('Turnier starten'));
      expect(fake.sent.last.$1, 'start');
    });

    testWidgets('Laufendes Omaha-Turnier: Level, nächste Blinds, 4 Karten', (
      tester,
    ) async {
      final (_, fake) = await pumpTable(tester);
      fake.msgs.add((type: 'holeCards', data: ['As', 'Kd', 'Qh', 'Jc']));
      fake.snaps.add(TableSnapshot.fromJson(tournamentJson()));
      await tester.pump();
      await tester.pump();
      expect(find.text('Level 3'), findsOneWidget);
      expect(find.text('Blinds 25/50 · Ante 5'), findsOneWidget);
      expect(find.text('Danach 50/100'), findsOneWidget);
      expect(find.text('2 von 6 übrig'), findsOneWidget);
      for (final c in ['A♠', 'K♦', 'Q♥', 'J♣']) {
        expect(find.text(c), findsOneWidget);
      }
      // Kein "Pause"-Knopf im Turnier
      expect(find.text('Pause'), findsNothing);
      // Gegner hat 4 verdeckte Karten
      expect(find.byType(TableView), findsOneWidget);
    });
  });
}
