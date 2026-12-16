import 'models.dart';

/// Schnellwahl-Beträge für Bet/Raise, jeweils als "erhöhen auf" und auf die
/// erlaubten Grenzen begrenzt.
class BetPreset {
  const BetPreset(this.label, this.amount);
  final String label;
  final int amount;
}

/// [pot] = aktueller Pot inkl. aller Einsätze, [myBet] = eigener Einsatz in dieser Runde.
List<BetPreset> betPresets(
  LegalActions legal, {
  required int pot,
  required int myBet,
}) {
  if (!legal.canRaise) return const [];
  int clamp(int v) => v < legal.minRaiseTo
      ? legal.minRaiseTo
      : (v > legal.maxRaiseTo ? legal.maxRaiseTo : v);
  // Pot-Größe nach dem Mitgehen als Basis ("Pot-Raise")
  final potAfterCall = pot + legal.callAmount;
  final callTo = myBet + legal.callAmount;
  final presets = <BetPreset>[
    BetPreset('Min', legal.minRaiseTo),
    BetPreset('½ Pot', clamp(callTo + potAfterCall ~/ 2)),
    BetPreset('Pot', clamp(callTo + potAfterCall)),
    BetPreset('All-in', legal.maxRaiseTo),
  ];
  // Doppelte Beträge entfernen (z. B. wenn der Stack klein ist)
  final seen = <int>{};
  return [
    for (final p in presets)
      if (seen.add(p.amount)) p,
  ];
}

/// Passende Aktion für einen gewählten Betrag.
PlayerAction actionForAmount(LegalActions legal, int amount) {
  if (amount >= legal.maxRaiseTo) return const PlayerAction(ActionType.allin);
  return PlayerAction(legal.isBet ? ActionType.bet : ActionType.raise, amount);
}
