import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../domain/models.dart';
import '../domain/settlement.dart';

final homeGameRepositoryProvider = Provider<HomeGameRepository>(
  (ref) => HomeGameRepository(ref.watch(supabaseProvider)),
);

final sessionsProvider = FutureProvider.family<List<GameSession>, String>(
  (ref, groupId) => ref.watch(homeGameRepositoryProvider).sessions(groupId),
);

final sessionDetailProvider = FutureProvider.family<SessionDetail, String>(
  (ref, sessionId) =>
      ref.watch(homeGameRepositoryProvider).sessionDetail(sessionId),
);

final settlementsProvider = FutureProvider.family<List<Settlement>, String>(
  (ref, groupId) => ref.watch(homeGameRepositoryProvider).settlements(groupId),
);

const _playerSelect =
    'id, member_id, cash_out_cents, group_members(display_name), '
    'session_buy_ins(id, kind, amount_cents, created_at)';

class HomeGameRepository {
  HomeGameRepository(this._db);
  final SupabaseClient _db;

  Future<List<GameSession>> sessions(String groupId) async {
    final rows = await _db
        .from('game_sessions')
        .select()
        .eq('group_id', groupId)
        .order('played_on', ascending: false)
        .order('created_at', ascending: false);
    return rows.map(GameSession.fromJson).toList();
  }

  Future<SessionDetail> sessionDetail(String sessionId) async {
    final s = await _db
        .from('game_sessions')
        .select()
        .eq('id', sessionId)
        .single();
    final players = await _db
        .from('session_players')
        .select(_playerSelect)
        .eq('session_id', sessionId)
        .order('created_at');
    return SessionDetail(
      session: GameSession.fromJson(s),
      players: players.map(SessionPlayer.fromJson).toList(),
    );
  }

  /// Legt einen Abend an, setzt die Spieler und bucht für jeden das erste Buy-in.
  Future<String> createSession({
    required String groupId,
    required String title,
    required DateTime playedOn,
    required int defaultBuyInCents,
    required List<String> memberIds,
  }) async {
    final session = await _db
        .from('game_sessions')
        .insert({
          'group_id': groupId,
          'title': title,
          'played_on': playedOn.toIso8601String().substring(0, 10),
          'default_buy_in_cents': defaultBuyInCents,
          'created_by': _db.auth.currentUser!.id,
        })
        .select('id')
        .single();
    final sessionId = session['id'] as String;
    for (final memberId in memberIds) {
      await addPlayer(sessionId, memberId, buyInCents: defaultBuyInCents);
    }
    return sessionId;
  }

  Future<void> addPlayer(
    String sessionId,
    String memberId, {
    int? buyInCents,
  }) async {
    final player = await _db
        .from('session_players')
        .insert({'session_id': sessionId, 'member_id': memberId})
        .select('id')
        .single();
    if (buyInCents != null) {
      await addBuyIn(player['id'] as String, BuyInKind.buyIn, buyInCents);
    }
  }

  Future<void> removePlayer(String sessionPlayerId) =>
      _db.from('session_players').delete().eq('id', sessionPlayerId);

  Future<void> addBuyIn(String sessionPlayerId, BuyInKind kind, int cents) =>
      _db.from('session_buy_ins').insert({
        'session_player_id': sessionPlayerId,
        'kind': kind.db,
        'amount_cents': cents,
      });

  Future<void> removeBuyIn(String buyInId) =>
      _db.from('session_buy_ins').delete().eq('id', buyInId);

  Future<void> deleteSession(String sessionId) =>
      _db.from('game_sessions').delete().eq('id', sessionId);

  /// Schließt den Abend ab. [cashOuts]: session_player_id -> Endstand in Cent.
  Future<void> finishSession(
    String sessionId,
    Map<String, int> cashOuts,
    List<Transfer> transfers,
  ) => _db.rpc(
    'finish_session',
    params: {
      'p_session_id': sessionId,
      'p_cash_outs': [
        for (final e in cashOuts.entries)
          {'session_player_id': e.key, 'cash_out_cents': e.value},
      ],
      'p_transfers': [
        for (final t in transfers)
          {
            'from_member_id': t.from,
            'to_member_id': t.to,
            'amount_cents': t.cents,
          },
      ],
    },
  );

  Future<List<Settlement>> settlements(String groupId) async {
    final rows = await _db
        .from('settlements')
        .select(
          'id, session_id, from_member_id, to_member_id, amount_cents, '
          'paid_at, game_sessions(title, played_on), '
          'from:group_members!settlements_from_member_id_fkey(display_name), '
          'to:group_members!settlements_to_member_id_fkey(display_name)',
        )
        .eq('group_id', groupId)
        .order('created_at', ascending: false);
    return rows.map(Settlement.fromJson).toList();
  }

  Future<void> setPaid(String settlementId, bool paid) => _db
      .from('settlements')
      .update({
        'paid_at': paid ? DateTime.now().toUtc().toIso8601String() : null,
      })
      .eq('id', settlementId);
}
