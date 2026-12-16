import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase.dart';
import '../domain/league.dart';

final leagueRepositoryProvider = Provider<LeagueRepository>(
  (ref) => LeagueRepository(ref.watch(supabaseProvider)),
);

/// Saisons einer Runde, neueste zuerst.
final seasonsProvider = FutureProvider.family<List<LeagueSeason>, String>(
  (ref, groupId) => ref.watch(leagueRepositoryProvider).seasons(groupId),
);

final standingsProvider = FutureProvider.family<List<StandingRow>, String>(
  (ref, seasonId) => ref.watch(leagueRepositoryProvider).standings(seasonId),
);

/// Letzte Turniere einer Runde (vom Spielserver gespeichert).
final groupTournamentsProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>(
      (ref, groupId) =>
          ref.watch(leagueRepositoryProvider).recentTournaments(groupId),
    );

class LeagueRepository {
  LeagueRepository(this._db);
  final SupabaseClient _db;

  Future<List<LeagueSeason>> seasons(String groupId) async {
    final rows = await _db
        .from('league_seasons')
        .select()
        .eq('group_id', groupId)
        .order('starts_on', ascending: false);
    return rows.map(LeagueSeason.fromJson).toList();
  }

  Future<LeagueSeason> createSeason(LeagueSeason s) async {
    final row = await _db
        .from('league_seasons')
        .insert(s.toInsertJson())
        .select()
        .single();
    return LeagueSeason.fromJson(row);
  }

  Future<List<StandingRow>> standings(String seasonId) async {
    final rows = await _db.rpc(
      'league_standings',
      params: {'p_season_id': seasonId},
    );
    return [
      for (final r in rows as List)
        StandingRow.fromJson(Map<String, dynamic>.from(r as Map)),
    ];
  }

  Future<void> addEvening({
    required String seasonId,
    required DateTime playedOn,
    required List<String> order,
  }) => _db
      .from('league_results')
      .insert(
        eveningRows(
          seasonId: seasonId,
          eveningId: randomUuid(),
          playedOn: playedOn,
          order: order,
        ),
      );

  Future<List<Map<String, dynamic>>> recentTournaments(String groupId) async {
    final rows = await _db
        .from('tournaments')
        .select(
          'id, name, variant, entrants, finished_at, tournament_results(display_name, place)',
        )
        .eq('group_id', groupId)
        .order('finished_at', ascending: false)
        .limit(10);
    return List<Map<String, dynamic>>.from(rows);
  }
}
