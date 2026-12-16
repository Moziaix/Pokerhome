/// Reine Dart-Modelle für den Online-Tisch (Stufe 2). Nur Spielgeld!
///
/// Die Daten kommen vom Colyseus-Spielserver (siehe server/README.md). Der
/// Server entscheidet alles; die App zeigt nur an und schickt Aktionen.
library;

import '../../omaha/domain/variant.dart';
import '../../tournaments/domain/tournament.dart';

int _int(Object? v) => v is num ? v.toInt() : int.tryParse('$v') ?? 0;
bool _bool(Object? v) => v == true;
String _str(Object? v) => v?.toString() ?? '';
List<String> _strings(Object? v) =>
    v is Iterable ? [for (final x in v) x.toString()] : const [];

enum Street { idle, preflop, flop, turn, river, showdown }

Street parseStreet(String s) =>
    Street.values.firstWhere((e) => e.name == s, orElse: () => Street.idle);

class SeatView {
  const SeatView({
    required this.playerId,
    required this.name,
    required this.seat,
    required this.stack,
    this.bet = 0,
    this.inHand = false,
    this.folded = false,
    this.allIn = false,
    this.sittingOut = false,
    this.connected = true,
    this.lastAction = '',
    this.shownCards = const [],
  });

  final String playerId;
  final String name;
  final int seat;
  final int stack;
  final int bet;
  final bool inHand;
  final bool folded;
  final bool allIn;
  final bool sittingOut;
  final bool connected;
  final String lastAction;
  final List<String> shownCards;

  factory SeatView.fromJson(Map<String, dynamic> j) => SeatView(
    playerId: _str(j['playerId']),
    name: _str(j['name']),
    seat: _int(j['seat']),
    stack: _int(j['stack']),
    bet: _int(j['bet']),
    inHand: _bool(j['inHand']),
    folded: _bool(j['folded']),
    allIn: _bool(j['allIn']),
    sittingOut: _bool(j['sittingOut']),
    connected: j['connected'] != false,
    lastAction: _str(j['lastAction']),
    shownCards: _strings(j['shownCards']),
  );
}

/// Öffentlicher Tischzustand (ohne verdeckte Handkarten).
class TableSnapshot {
  const TableSnapshot({
    this.groupId = '',
    this.variant = GameVariant.holdem,
    this.tournament,
    this.maxSeats = 6,
    this.smallBlind = 5,
    this.bigBlind = 10,
    this.ante = 0,
    this.startingStack = 1000,
    this.turnSeconds = 30,
    this.handNumber = 0,
    this.street = Street.idle,
    this.board = const [],
    this.pot = 0,
    this.currentBet = 0,
    this.buttonSeat = -1,
    this.toActSeat = -1,
    this.turnDeadline,
    this.lastHandSummary = '',
    this.players = const [],
  });

  final String groupId;

  /// Hold'em (No-Limit) oder Omaha (Pot-Limit), Stufe 3.
  final GameVariant variant;

  /// Nur bei Turnier-Tischen gesetzt (Stufe 3).
  final TournamentInfo? tournament;
  final int maxSeats;
  final int smallBlind;
  final int bigBlind;
  final int ante;
  final int startingStack;
  final int turnSeconds;
  final int handNumber;
  final Street street;
  final List<String> board;
  final int pot;
  final int currentBet;
  final int buttonSeat;
  final int toActSeat;
  final DateTime? turnDeadline;
  final String lastHandSummary;

  /// Nach Platznummer sortiert.
  final List<SeatView> players;

  bool get handInProgress => street != Street.idle;

  SeatView? playerById(String id) {
    for (final p in players) {
      if (p.playerId == id) return p;
    }
    return null;
  }

  SeatView? get playerToAct {
    for (final p in players) {
      if (p.seat == toActSeat) return p;
    }
    return null;
  }

  factory TableSnapshot.fromJson(Map<String, dynamic> j) {
    final rawPlayers = j['players'];
    final players = <SeatView>[
      if (rawPlayers is Map)
        for (final v in rawPlayers.values)
          SeatView.fromJson(Map<String, dynamic>.from(v as Map)),
      if (rawPlayers is List)
        for (final v in rawPlayers)
          SeatView.fromJson(Map<String, dynamic>.from(v as Map)),
    ]..sort((a, b) => a.seat.compareTo(b.seat));
    final deadline = _int(j['turnDeadline']);
    return TableSnapshot(
      groupId: _str(j['groupId']),
      variant: GameVariant.parse(_str(j['variant'])),
      tournament: TournamentInfo.fromSnapshotJson(j),
      maxSeats: _int(j['maxSeats']),
      smallBlind: _int(j['smallBlind']),
      bigBlind: _int(j['bigBlind']),
      ante: _int(j['ante']),
      startingStack: _int(j['startingStack']),
      turnSeconds: _int(j['turnSeconds']),
      handNumber: _int(j['handNumber']),
      street: parseStreet(_str(j['street'])),
      board: _strings(j['board']),
      pot: _int(j['pot']),
      currentBet: _int(j['currentBet']),
      buttonSeat: _int(j['buttonSeat']),
      toActSeat: _int(j['toActSeat']),
      turnDeadline: deadline > 0
          ? DateTime.fromMillisecondsSinceEpoch(deadline)
          : null,
      lastHandSummary: _str(j['lastHandSummary']),
      players: players,
    );
  }
}

/// Was der Spieler am Zug tun darf ("yourTurn" vom Server).
class LegalActions {
  const LegalActions({
    required this.canCheck,
    required this.callAmount,
    required this.isBet,
    required this.canRaise,
    required this.minRaiseTo,
    required this.maxRaiseTo,
  });

  final bool canCheck;
  final int callAmount;
  final bool isBet;
  final bool canRaise;
  final int minRaiseTo;
  final int maxRaiseTo;

  factory LegalActions.fromJson(Map<String, dynamic> j) => LegalActions(
    canCheck: _bool(j['canCheck']),
    callAmount: _int(j['callAmount']),
    isBet: _bool(j['isBet']),
    canRaise: _bool(j['canRaise']),
    minRaiseTo: _int(j['minRaiseTo']),
    maxRaiseTo: _int(j['maxRaiseTo']),
  );
}

enum ActionType { fold, check, call, bet, raise, allin }

class PlayerAction {
  const PlayerAction(this.type, [this.amount]);
  final ActionType type;

  /// Bei bet/raise: Gesamteinsatz in dieser Setzrunde ("erhöhen auf").
  final int? amount;

  Map<String, dynamic> toJson() => {
    'type': type.name,
    if (amount != null) 'amount': amount,
  };
}

/// Eine Hand aus dem Handverlauf (Server-Nachricht "handEnded"/"history" oder
/// Spalte `online_hands.history`). Fremde verdeckte Karten sind bereits entfernt.
class HandRecord {
  const HandRecord({
    required this.handId,
    required this.handNumber,
    required this.endedAt,
    required this.smallBlind,
    required this.bigBlind,
    required this.board,
    required this.players,
    required this.actions,
    required this.pots,
    required this.showdown,
  });

  final String handId;
  final int handNumber;
  final DateTime? endedAt;
  final int smallBlind;
  final int bigBlind;
  final List<String> board;
  final List<HandPlayer> players;
  final List<HandAction> actions;
  final List<PotRecord> pots;
  final List<ShowdownRecord> showdown;

  int get totalPot => pots.fold(0, (s, p) => s + p.amount);

  String nameOf(String playerId) {
    for (final p in players) {
      if (p.playerId == playerId) return p.name;
    }
    return 'Spieler';
  }

  HandPlayer? player(String playerId) {
    for (final p in players) {
      if (p.playerId == playerId) return p;
    }
    return null;
  }

  factory HandRecord.fromJson(Map<String, dynamic> j) {
    List<Map<String, dynamic>> list(String k) => [
      for (final x in (j[k] as List? ?? const []))
        Map<String, dynamic>.from(x as Map),
    ];
    return HandRecord(
      handId: _str(j['handId']),
      handNumber: _int(j['handNumber']),
      endedAt: DateTime.tryParse(_str(j['endedAt'])),
      smallBlind: _int(j['smallBlind']),
      bigBlind: _int(j['bigBlind']),
      board: _strings(j['board']),
      players: list('players').map(HandPlayer.fromJson).toList(),
      actions: list('actions').map(HandAction.fromJson).toList(),
      pots: list('pots').map(PotRecord.fromJson).toList(),
      showdown: list('showdown').map(ShowdownRecord.fromJson).toList(),
    );
  }
}

class HandPlayer {
  const HandPlayer({
    required this.playerId,
    required this.name,
    required this.seat,
    required this.holeCards,
    required this.net,
  });
  final String playerId;
  final String name;
  final int seat;
  final List<String> holeCards;
  final int net;

  factory HandPlayer.fromJson(Map<String, dynamic> j) => HandPlayer(
    playerId: _str(j['playerId']),
    name: _str(j['name']),
    seat: _int(j['seat']),
    holeCards: _strings(j['holeCards']),
    net: _int(j['net']),
  );
}

class HandAction {
  const HandAction({
    required this.street,
    required this.playerId,
    required this.type,
    required this.amount,
    required this.betTo,
  });
  final Street street;
  final String playerId;
  final String type;
  final int amount;
  final int betTo;

  factory HandAction.fromJson(Map<String, dynamic> j) => HandAction(
    street: parseStreet(_str(j['street'])),
    playerId: _str(j['playerId']),
    type: _str(j['type']),
    amount: _int(j['amount']),
    betTo: _int(j['betTo']),
  );
}

class PotRecord {
  const PotRecord({required this.amount, required this.winners});
  final int amount;
  final List<({String playerId, int amount})> winners;

  factory PotRecord.fromJson(Map<String, dynamic> j) => PotRecord(
    amount: _int(j['amount']),
    winners: [
      for (final w in (j['winners'] as List? ?? const []))
        (playerId: _str((w as Map)['playerId']), amount: _int(w['amount'])),
    ],
  );
}

class ShowdownRecord {
  const ShowdownRecord({
    required this.playerId,
    required this.holeCards,
    required this.handName,
  });
  final String playerId;
  final List<String> holeCards;
  final String handName;

  factory ShowdownRecord.fromJson(Map<String, dynamic> j) => ShowdownRecord(
    playerId: _str(j['playerId']),
    holeCards: _strings(j['holeCards']),
    handName: _str(j['handName']),
  );
}

/// Eine Zeile der View `online_player_stats`.
class OnlineStats {
  const OnlineStats({
    required this.userId,
    required this.displayName,
    required this.handsPlayed,
    required this.handsWon,
    required this.vpipPct,
    required this.pfrPct,
    required this.showdowns,
    required this.showdownsWon,
    required this.netChips,
    required this.biggestPotWonChips,
  });

  final String userId;
  final String displayName;
  final int handsPlayed;
  final int handsWon;
  final double vpipPct;
  final double pfrPct;
  final int showdowns;
  final int showdownsWon;
  final int netChips;
  final int biggestPotWonChips;

  double get winRatePct => handsPlayed == 0 ? 0 : 100 * handsWon / handsPlayed;

  factory OnlineStats.fromJson(Map<String, dynamic> j) => OnlineStats(
    userId: _str(j['user_id']),
    displayName: _str(j['display_name']),
    handsPlayed: _int(j['hands_played']),
    handsWon: _int(j['hands_won']),
    vpipPct: (j['vpip_pct'] as num?)?.toDouble() ?? 0,
    pfrPct: (j['pfr_pct'] as num?)?.toDouble() ?? 0,
    showdowns: _int(j['showdowns']),
    showdownsWon: _int(j['showdowns_won']),
    netChips: _int(j['net_chips']),
    biggestPotWonChips: _int(j['biggest_pot_won_chips']),
  );

  /// Mehrere Zeilen (pro Gruppe) eines Spielers zusammenfassen.
  static List<OnlineStats> mergeByUser(List<OnlineStats> rows) {
    final byUser = <String, List<OnlineStats>>{};
    for (final r in rows) {
      byUser.putIfAbsent(r.userId, () => []).add(r);
    }
    final out = <OnlineStats>[];
    for (final list in byUser.values) {
      final hands = list.fold(0, (s, r) => s + r.handsPlayed);
      double weighted(double Function(OnlineStats) f) => hands == 0
          ? 0
          : list.fold(0.0, (s, r) => s + f(r) * r.handsPlayed) / hands;
      out.add(
        OnlineStats(
          userId: list.first.userId,
          displayName: list.last.displayName,
          handsPlayed: hands,
          handsWon: list.fold(0, (s, r) => s + r.handsWon),
          vpipPct: weighted((r) => r.vpipPct),
          pfrPct: weighted((r) => r.pfrPct),
          showdowns: list.fold(0, (s, r) => s + r.showdowns),
          showdownsWon: list.fold(0, (s, r) => s + r.showdownsWon),
          netChips: list.fold(0, (s, r) => s + r.netChips),
          biggestPotWonChips: list.fold(
            0,
            (m, r) => r.biggestPotWonChips > m ? r.biggestPotWonChips : m,
          ),
        ),
      );
    }
    out.sort((a, b) => b.netChips.compareTo(a.netChips));
    return out;
  }
}
