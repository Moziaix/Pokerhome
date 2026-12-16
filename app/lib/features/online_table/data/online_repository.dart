import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase.dart';
import '../domain/models.dart';

/// Online-Statistik aus der View `online_player_stats`. Ohne [groupId] über alle
/// Tische zusammengefasst. RLS: nur Hände, an denen man selbst beteiligt war.
final onlineStatsProvider = FutureProvider.family<List<OnlineStats>, String?>((
  ref,
  groupId,
) async {
  var query = ref.watch(supabaseProvider).from('online_player_stats').select();
  if (groupId != null) query = query.eq('group_id', groupId);
  final rows = await query;
  return OnlineStats.mergeByUser(rows.map(OnlineStats.fromJson).toList());
});

/// Eigene letzte Hände (Handverlauf), neueste zuerst. Eigene Handkarten kommen
/// aus `online_hand_hole_cards`, fremde nur, wenn sie beim Showdown gezeigt wurden.
final myOnlineHandsProvider = FutureProvider<List<HandRecord>>((ref) async {
  final db = ref.watch(supabaseProvider);
  final hands = await db
      .from('online_hands')
      .select('id, history')
      .order('ended_at', ascending: false)
      .limit(50);
  final myId = db.auth.currentUser?.id;
  final ids = [for (final h in hands) h['id'] as String];
  final cards = ids.isEmpty || myId == null
      ? const <Map<String, dynamic>>[]
      : await db
            .from('online_hand_hole_cards')
            .select('hand_id, cards')
            .eq('user_id', myId)
            .inFilter('hand_id', ids);
  final myCards = {
    for (final c in cards)
      c['hand_id'] as String: [for (final x in c['cards'] as List) '$x'],
  };
  return [
    for (final h in hands)
      _withMyCards(
        HandRecord.fromJson(Map<String, dynamic>.from(h['history'] as Map)),
        myId,
        myCards[h['id']],
      ),
  ];
});

HandRecord _withMyCards(HandRecord h, String? myId, List<String>? cards) {
  if (myId == null || cards == null) return h;
  return HandRecord(
    handId: h.handId,
    handNumber: h.handNumber,
    endedAt: h.endedAt,
    smallBlind: h.smallBlind,
    bigBlind: h.bigBlind,
    board: h.board,
    actions: h.actions,
    pots: h.pots,
    showdown: h.showdown,
    players: [
      for (final p in h.players)
        p.playerId == myId
            ? HandPlayer(
                playerId: p.playerId,
                name: p.name,
                seat: p.seat,
                holeCards: cards,
                net: p.net,
              )
            : p,
    ],
  );
}
