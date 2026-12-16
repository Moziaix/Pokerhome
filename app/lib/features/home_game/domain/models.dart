class GameSession {
  const GameSession({
    required this.id,
    required this.groupId,
    required this.title,
    required this.playedOn,
    required this.defaultBuyInCents,
    required this.status,
  });

  final String id;
  final String groupId;
  final String title;
  final DateTime playedOn;
  final int defaultBuyInCents;
  final String status;

  bool get isRunning => status == 'running';

  factory GameSession.fromJson(Map<String, dynamic> j) => GameSession(
    id: j['id'] as String,
    groupId: j['group_id'] as String,
    title: j['title'] as String,
    playedOn: DateTime.parse(j['played_on'] as String),
    defaultBuyInCents: (j['default_buy_in_cents'] as num).toInt(),
    status: j['status'] as String,
  );
}

enum BuyInKind {
  buyIn('buy_in', 'Buy-in'),
  rebuy('rebuy', 'Rebuy'),
  addOn('add_on', 'Add-on');

  const BuyInKind(this.db, this.label);
  final String db;
  final String label;

  static BuyInKind fromDb(String v) =>
      values.firstWhere((k) => k.db == v, orElse: () => buyIn);
}

class BuyIn {
  const BuyIn({
    required this.id,
    required this.kind,
    required this.cents,
    required this.createdAt,
  });

  final String id;
  final BuyInKind kind;
  final int cents;
  final DateTime createdAt;

  factory BuyIn.fromJson(Map<String, dynamic> j) => BuyIn(
    id: j['id'] as String,
    kind: BuyInKind.fromDb(j['kind'] as String),
    cents: (j['amount_cents'] as num).toInt(),
    createdAt: DateTime.parse(j['created_at'] as String),
  );
}

class SessionPlayer {
  const SessionPlayer({
    required this.id,
    required this.memberId,
    required this.name,
    required this.buyIns,
    this.cashOutCents,
  });

  final String id;
  final String memberId;
  final String name;
  final List<BuyIn> buyIns;
  final int? cashOutCents;

  int get buyInCents => buyIns.fold(0, (sum, b) => sum + b.cents);
  int get rebuyCount => buyIns.where((b) => b.kind != BuyInKind.buyIn).length;
  int? get netCents => cashOutCents == null ? null : cashOutCents! - buyInCents;

  factory SessionPlayer.fromJson(Map<String, dynamic> j) {
    final buyIns =
        (j['session_buy_ins'] as List? ?? const [])
            .map((b) => BuyIn.fromJson(b as Map<String, dynamic>))
            .toList()
          ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return SessionPlayer(
      id: j['id'] as String,
      memberId: j['member_id'] as String,
      name:
          (j['group_members'] as Map<String, dynamic>)['display_name']
              as String,
      cashOutCents: (j['cash_out_cents'] as num?)?.toInt(),
      buyIns: buyIns,
    );
  }
}

class SessionDetail {
  const SessionDetail({required this.session, required this.players});

  final GameSession session;
  final List<SessionPlayer> players;

  int get potCents => players.fold(0, (sum, p) => sum + p.buyInCents);
}

class Settlement {
  const Settlement({
    required this.id,
    required this.sessionId,
    required this.fromMemberId,
    required this.fromName,
    required this.toMemberId,
    required this.toName,
    required this.cents,
    required this.sessionTitle,
    required this.playedOn,
    this.paidAt,
  });

  final String id;
  final String sessionId;
  final String fromMemberId;
  final String fromName;
  final String toMemberId;
  final String toName;
  final int cents;
  final String sessionTitle;
  final DateTime playedOn;
  final DateTime? paidAt;

  bool get isPaid => paidAt != null;

  factory Settlement.fromJson(Map<String, dynamic> j) {
    final s = j['game_sessions'] as Map<String, dynamic>;
    return Settlement(
      id: j['id'] as String,
      sessionId: j['session_id'] as String,
      fromMemberId: j['from_member_id'] as String,
      fromName: (j['from'] as Map<String, dynamic>)['display_name'] as String,
      toMemberId: j['to_member_id'] as String,
      toName: (j['to'] as Map<String, dynamic>)['display_name'] as String,
      cents: (j['amount_cents'] as num).toInt(),
      sessionTitle: s['title'] as String,
      playedOn: DateTime.parse(s['played_on'] as String),
      paidAt: j['paid_at'] == null
          ? null
          : DateTime.parse(j['paid_at'] as String),
    );
  }
}
