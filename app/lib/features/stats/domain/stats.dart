/// Live-Statistik aus abgeschlossenen Abenden (View `session_results`).
library;

class SessionResult {
  const SessionResult({
    required this.sessionId,
    required this.memberId,
    required this.playedOn,
    required this.buyInCents,
    required this.netCents,
  });

  final String sessionId;
  final String memberId;
  final DateTime playedOn;
  final int buyInCents;
  final int netCents;

  factory SessionResult.fromJson(Map<String, dynamic> j) => SessionResult(
    sessionId: j['session_id'] as String,
    memberId: j['member_id'] as String,
    playedOn: DateTime.parse(j['played_on'] as String),
    buyInCents: (j['buy_in_cents'] as num).toInt(),
    netCents: (j['net_cents'] as num).toInt(),
  );
}

class PlayerStats {
  const PlayerStats({
    required this.memberId,
    required this.sessions,
    required this.netCents,
    required this.buyInCents,
    required this.winningSessions,
    required this.bestCents,
    required this.worstCents,
    required this.history,
  });

  final String memberId;
  final int sessions;
  final int netCents;
  final int buyInCents;
  final int winningSessions;
  final int bestCents;
  final int worstCents;

  /// Kumulierter Gewinn nach jedem Abend, chronologisch.
  final List<int> history;

  double get winRate => sessions == 0 ? 0 : winningSessions / sessions;
  int get averageCents => sessions == 0 ? 0 : (netCents / sessions).round();

  /// Return on Investment in Prozent der eingesetzten Buy-ins.
  double get roi => buyInCents == 0 ? 0 : netCents / buyInCents * 100;
}

/// Rangliste, sortiert nach Gesamtgewinn. Optional nur ein Jahr.
List<PlayerStats> leaderboard(List<SessionResult> results, {int? year}) {
  final filtered = year == null
      ? results
      : results.where((r) => r.playedOn.year == year).toList();
  final byMember = <String, List<SessionResult>>{};
  for (final r in filtered) {
    byMember.putIfAbsent(r.memberId, () => []).add(r);
  }
  final stats = byMember.entries.map((e) {
    final list = [...e.value]..sort((a, b) => a.playedOn.compareTo(b.playedOn));
    var running = 0;
    final history = <int>[];
    for (final r in list) {
      running += r.netCents;
      history.add(running);
    }
    final nets = list.map((r) => r.netCents);
    return PlayerStats(
      memberId: e.key,
      sessions: list.length,
      netCents: running,
      buyInCents: list.fold(0, (s, r) => s + r.buyInCents),
      winningSessions: list.where((r) => r.netCents > 0).length,
      bestCents: nets.reduce((a, b) => a > b ? a : b),
      worstCents: nets.reduce((a, b) => a < b ? a : b),
      history: history,
    );
  }).toList()..sort((a, b) => b.netCents.compareTo(a.netCents));
  return stats;
}

/// Jahre, in denen gespielt wurde (absteigend).
List<int> yearsPlayed(List<SessionResult> results) =>
    results.map((r) => r.playedOn.year).toSet().toList()
      ..sort((a, b) => b.compareTo(a));
