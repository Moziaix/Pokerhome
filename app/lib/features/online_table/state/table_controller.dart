import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase.dart';
import '../../tournaments/domain/tournament.dart';
import '../data/table_connection.dart';
import '../domain/models.dart';

enum ConnectionStatus { disconnected, connecting, connected }

class OnlineTableState {
  const OnlineTableState({
    this.status = ConnectionStatus.disconnected,
    this.snapshot,
    this.myPlayerId,
    this.myCards = const [],
    this.legal,
    this.lastHand,
    this.handsThisSession = const [],
    this.error,
    this.info,
    this.busted = false,
    this.rebuyOfferUntil,
    this.tournamentResults = const [],
  });

  final ConnectionStatus status;
  final TableSnapshot? snapshot;
  final String? myPlayerId;
  final List<String> myCards;

  /// Nur gesetzt, wenn ich am Zug bin.
  final LegalActions? legal;
  final HandRecord? lastHand;
  final List<HandRecord> handsThisSession;

  /// Letzte Fehlermeldung (wird von der UI einmal angezeigt).
  final String? error;

  /// Hinweis ohne Fehler, z. B. "Anna ist raus (Platz 4)" (wird einmal angezeigt).
  final String? info;
  final bool busted;

  /// Turnier: bis wann ein Rebuy angenommen werden kann.
  final DateTime? rebuyOfferUntil;

  /// Turnier: Endstand, sobald das Turnier vorbei ist.
  final List<TournamentResult> tournamentResults;

  SeatView? get me =>
      myPlayerId == null ? null : snapshot?.playerById(myPlayerId!);

  bool get myTurn {
    final s = snapshot;
    final m = me;
    return legal != null && s != null && m != null && s.toActSeat == m.seat;
  }

  OnlineTableState copyWith({
    ConnectionStatus? status,
    TableSnapshot? snapshot,
    String? myPlayerId,
    List<String>? myCards,
    LegalActions? Function()? legal,
    HandRecord? lastHand,
    List<HandRecord>? handsThisSession,
    String? Function()? error,
    String? Function()? info,
    bool? busted,
    DateTime? Function()? rebuyOfferUntil,
    List<TournamentResult>? tournamentResults,
  }) => OnlineTableState(
    status: status ?? this.status,
    snapshot: snapshot ?? this.snapshot,
    myPlayerId: myPlayerId ?? this.myPlayerId,
    myCards: myCards ?? this.myCards,
    legal: legal != null ? legal() : this.legal,
    lastHand: lastHand ?? this.lastHand,
    handsThisSession: handsThisSession ?? this.handsThisSession,
    error: error != null ? error() : this.error,
    info: info != null ? info() : this.info,
    busted: busted ?? this.busted,
    rebuyOfferUntil: rebuyOfferUntil != null
        ? rebuyOfferUntil()
        : this.rebuyOfferUntil,
    tournamentResults: tournamentResults ?? this.tournamentResults,
  );
}

/// Wie die App sich mit dem Spielserver verbindet. In Tests überschreibbar.
final tableConnectorProvider = Provider<TableConnector>(
  (ref) => connectColyseus,
);

final onlineTableProvider =
    NotifierProvider<OnlineTableController, OnlineTableState>(
      OnlineTableController.new,
    );

/// Hält die Verbindung zum Online-Tisch (bleibt beim Tab-Wechsel bestehen).
class OnlineTableController extends Notifier<OnlineTableState> {
  TableConnection? _conn;
  final _subs = <StreamSubscription>[];
  Completer<VoiceCredentials>? _voice;

  @override
  OnlineTableState build() {
    ref.onDispose(_dispose);
    return const OnlineTableState();
  }

  Future<void> join(JoinOptions options) async {
    if (state.status != ConnectionStatus.disconnected) return;
    final auth = ref.read(supabaseProvider).auth;
    final token = auth.currentSession?.accessToken;
    final userId = auth.currentUser?.id;
    if (token == null || userId == null) {
      state = state.copyWith(error: () => 'Bitte zuerst anmelden');
      return;
    }
    state = OnlineTableState(
      status: ConnectionStatus.connecting,
      myPlayerId: userId,
    );
    try {
      final conn = await ref.read(tableConnectorProvider)(options, token);
      attach(conn);
    } catch (e) {
      state = OnlineTableState(
        error: 'Verbindung zum Spielserver fehlgeschlagen: $e',
      );
    }
  }

  /// Verbindung übernehmen (auch für Tests).
  void attach(TableConnection conn, {String? myPlayerId}) {
    _conn = conn;
    state = state.copyWith(
      status: ConnectionStatus.connected,
      myPlayerId: myPlayerId,
    );
    _subs
      ..add(conn.snapshots.listen(_onSnapshot))
      ..add(conn.messages.listen(_onMessage));
    conn.closed.then((_) {
      if (identical(_conn, conn)) {
        _clear();
        state = const OnlineTableState();
      }
    });
  }

  void act(PlayerAction action) {
    _conn?.send('action', action.toJson());
    state = state.copyWith(legal: () => null);
  }

  void sitOut() => _conn?.send('sitOut');
  void sitIn() => _conn?.send('sitIn');

  void rebuy() {
    _conn?.send('rebuy');
    state = state.copyWith(busted: false, rebuyOfferUntil: () => null);
  }

  /// Turnier starten (nur der Gastgeber).
  void startTournament() => _conn?.send('start');

  /// Kurzlebiges Sprachchat-Token vom Spielserver holen (Stufe 3).
  Future<VoiceCredentials> requestVoiceToken() {
    final conn = _conn;
    if (conn == null) {
      return Future.error(StateError('Nicht mit einem Tisch verbunden'));
    }
    final c = _voice ??= Completer<VoiceCredentials>();
    conn.send('voiceToken');
    return c.future.timeout(
      const Duration(seconds: 10),
      onTimeout: () {
        _voice = null;
        throw TimeoutException('Sprachchat antwortet nicht');
      },
    );
  }

  void clearError() => state = state.copyWith(error: () => null);
  void clearInfo() => state = state.copyWith(info: () => null);

  Future<void> leave() async {
    final conn = _conn;
    _clear();
    state = const OnlineTableState();
    await conn?.leave();
  }

  void _onSnapshot(TableSnapshot s) {
    final me = state.myPlayerId == null
        ? null
        : s.playerById(state.myPlayerId!);
    final stillMyTurn = me != null && s.toActSeat == me.seat;
    state = state.copyWith(snapshot: s, legal: stillMyTurn ? null : () => null);
  }

  void _onMessage(ServerMessage m) {
    switch (m.type) {
      case 'holeCards':
        state = state.copyWith(myCards: [for (final c in m.data as List) '$c']);
      case 'yourTurn':
        state = state.copyWith(
          legal: () =>
              LegalActions.fromJson(Map<String, dynamic>.from(m.data as Map)),
        );
      case 'handEnded':
        final hand = HandRecord.fromJson(
          Map<String, dynamic>.from(m.data as Map),
        );
        state = state.copyWith(
          lastHand: hand,
          myCards: const [],
          legal: () => null,
          handsThisSession: [hand, ...state.handsThisSession.take(49)],
        );
      case 'busted':
        state = state.copyWith(busted: true);
      case 'rebuyOffer':
        final data = m.data;
        final seconds = data is Map
            ? (data['seconds'] as num?)?.toInt() ?? 20
            : 20;
        state = state.copyWith(
          busted: true,
          rebuyOfferUntil: () => DateTime.now().add(Duration(seconds: seconds)),
        );
      case 'eliminated':
        final data = m.data;
        if (data is Map) {
          final mine = data['playerId'] == state.myPlayerId;
          state = state.copyWith(
            busted: mine ? false : null,
            rebuyOfferUntil: mine ? () => null : null,
            info: () => mine
                ? 'Du bist ausgeschieden – Platz ${data['place']}'
                : '${data['name']} ist ausgeschieden (Platz ${data['place']})',
          );
        }
      case 'levelUp':
        final data = m.data;
        if (data is Map) {
          state = state.copyWith(
            info: () =>
                'Level ${data['level']}: Blinds ${data['smallBlind']}/${data['bigBlind']}'
                '${(data['ante'] ?? 0) != 0 ? ', Ante ${data['ante']}' : ''}',
          );
        }
      case 'tournamentFinished':
        state = state.copyWith(
          tournamentResults: TournamentResult.listFromMessage(m.data),
          legal: () => null,
        );
      case 'voiceToken':
        final data = m.data;
        final c = _voice;
        _voice = null;
        if (c != null && !c.isCompleted && data is Map) {
          c.complete(
            VoiceCredentials(
              url: '${data['url']}',
              token: '${data['token']}',
              room: '${data['room']}',
            ),
          );
        }
      case 'error':
        final data = m.data;
        final msg = data is Map ? '${data['message']}' : '$data';
        final c = _voice;
        if (c != null && !c.isCompleted && msg.contains('Sprachchat')) {
          _voice = null;
          c.completeError(StateError(msg));
          return;
        }
        state = state.copyWith(error: () => msg);
    }
  }

  void _clear() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _conn = null;
  }

  void _dispose() {
    final conn = _conn;
    _clear();
    conn?.leave();
  }
}

/// Zugangsdaten für den Sprachchat des Tisches (LiveKit).
class VoiceCredentials {
  const VoiceCredentials({
    required this.url,
    required this.token,
    required this.room,
  });
  final String url;
  final String token;
  final String room;
}
