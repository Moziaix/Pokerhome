/// Spielvarianten am Online-Tisch (Stufe 3: Omaha).
enum GameVariant {
  holdem('Texas Hold’em', 'No-Limit', 2),
  omaha('Omaha', 'Pot-Limit, 4 Karten', 4),
  omaha5('Omaha 5', 'Pot-Limit, 5 Karten', 5);

  const GameVariant(this.label, this.limitLabel, this.holeCards);
  final String label;
  final String limitLabel;
  final int holeCards;

  bool get isPotLimit => this != GameVariant.holdem;

  /// Kurzregel für die Lobby.
  String get ruleHint => switch (this) {
    GameVariant.holdem => 'Beste 5 aus deinen 2 Karten und dem Board.',
    _ =>
      'Du musst genau 2 deiner $holeCards Karten und genau 3 vom Board benutzen. '
          'Erhöhen höchstens um den Pot.',
  };

  static GameVariant parse(String s) => GameVariant.values.firstWhere(
    (v) => v.name == s,
    orElse: () => GameVariant.holdem,
  );
}
