/// Turnier-Modelle (Stufe 3). Nur Spielgeld, keine Verbindung zur Abrechnung.
///
/// Die Daten kommen vom Turnier-Raum des Spielservers (server/src/TournamentRoom.ts).
library;

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
String _str(Object? v) => v?.toString() ?? '';

enum TournamentStatus { registering, running, finished }

TournamentStatus parseTournamentStatus(String s) => TournamentStatus.values
    .firstWhere((e) => e.name == s, orElse: () => TournamentStatus.registering);

/// Turnier-Teil des öffentlichen Tischzustands.
class TournamentInfo {
  const TournamentInfo({
    required this.name,
    required this.status,
    required this.hostId,
    this.level = 0,
    this.levelEndsAt,
    this.onBreak = false,
    this.nextSmallBlind = 0,
    this.nextBigBlind = 0,
    this.nextAnte = 0,
    this.entrants = 0,
    this.playersLeft = 0,
    this.prizePool = 0,
    this.leagueSeasonId = '',
  });

  final String name;
  final TournamentStatus status;
  final String hostId;
  final int level;
  final DateTime? levelEndsAt;
  final bool onBreak;
  final int nextSmallBlind;
  final int nextBigBlind;
  final int nextAnte;
  final int entrants;
  final int playersLeft;
  final int prizePool;
  final String leagueSeasonId;

  /// Liefert null, wenn der Zustand von einem normalen Cash-Tisch stammt.
  static TournamentInfo? fromSnapshotJson(Map<String, dynamic> j) {
    if (!j.containsKey('status') || !j.containsKey('level')) return null;
    final ends = _int(j['levelEndsAt']);
    return TournamentInfo(
      name: _str(j['name']),
      status: parseTournamentStatus(_str(j['status'])),
      hostId: _str(j['hostId']),
      level: _int(j['level']),
      levelEndsAt: ends > 0 ? DateTime.fromMillisecondsSinceEpoch(ends) : null,
      onBreak: j['onBreak'] == true,
      nextSmallBlind: _int(j['nextSmallBlind']),
      nextBigBlind: _int(j['nextBigBlind']),
      nextAnte: _int(j['nextAnte']),
      entrants: _int(j['entrants']),
      playersLeft: _int(j['playersLeft']),
      prizePool: _int(j['prizePool']),
      leagueSeasonId: _str(j['leagueSeasonId']),
    );
  }
}

/// Endstand eines Turniers ("tournamentFinished").
class TournamentResult {
  const TournamentResult({
    required this.playerId,
    required this.name,
    required this.place,
    this.prize = 0,
    this.rebuys = 0,
    this.knockouts = 0,
  });

  final String playerId;
  final String name;
  final int place;
  final int prize;
  final int rebuys;
  final int knockouts;

  factory TournamentResult.fromJson(Map<String, dynamic> j) => TournamentResult(
    playerId: _str(j['playerId']),
    name: _str(j['name']),
    place: _int(j['place']),
    prize: _int(j['prize']),
    rebuys: _int(j['rebuys']),
    knockouts: _int(j['knockouts']),
  );

  static List<TournamentResult> listFromMessage(Object? data) {
    if (data is! Map) return const [];
    final raw = data['results'];
    if (raw is! List) return const [];
    return [
      for (final r in raw)
        TournamentResult.fromJson(Map<String, dynamic>.from(r as Map)),
    ]..sort((a, b) => a.place.compareTo(b.place));
  }
}

/// Geschwindigkeit der Blind-Struktur (siehe packages/stage3-core).
enum TournamentSpeed {
  turbo('Turbo', '≈ 6 Min. pro Level'),
  normal('Normal', '≈ 12 Min. pro Level'),
  deep('Lang', '≈ 20 Min. pro Level');

  const TournamentSpeed(this.label, this.hint);
  final String label;
  final String hint;
}

/// Optionen beim Anlegen eines Sit & Go (werden an den Server geschickt).
class TournamentOptions {
  const TournamentOptions({
    this.name = 'Turnier',
    this.speed = TournamentSpeed.normal,
    this.targetMinutes = 90,
    this.startingStack = 1500,
    this.rebuyPhase = false,
    this.leagueSeasonId,
  });

  final String name;
  final TournamentSpeed speed;
  final int targetMinutes;
  final int startingStack;

  /// Rebuys in den ersten 3 Levels, höchstens einer pro Spieler.
  final bool rebuyPhase;
  final String? leagueSeasonId;

  Map<String, dynamic> toJson() => {
    'name': name,
    'speed': speed.name,
    'targetMinutes': targetMinutes,
    'startingStack': startingStack,
    'withAnte': true,
    'rebuyUntilLevel': rebuyPhase ? 3 : 0,
    'maxRebuys': rebuyPhase ? 1 : 0,
    'leagueSeasonId': ?leagueSeasonId,
  };
}

/// Platz als Text, z. B. "1." mit Pokal.
String placeLabel(int place) => switch (place) {
  1 => '🥇 1.',
  2 => '🥈 2.',
  3 => '🥉 3.',
  _ => '$place.',
};
