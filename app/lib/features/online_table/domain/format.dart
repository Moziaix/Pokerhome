import 'package:intl/intl.dart';

import 'models.dart';

/// Spielgeld-Chips mit Tausenderpunkt, z. B. "1.250".
String formatChips(int chips, {bool signed = false}) {
  final text = NumberFormat.decimalPattern('de').format(chips);
  return signed && chips > 0 ? '+$text' : text;
}

const _suitSymbols = {'s': '♠', 'h': '♥', 'd': '♦', 'c': '♣'};

/// "Td" -> "10♦"
String cardLabel(String card) {
  if (card.length != 2) return card;
  final rank = card[0] == 'T' ? '10' : card[0];
  return '$rank${_suitSymbols[card[1]] ?? card[1]}';
}

bool isRedCard(String card) => card.endsWith('h') || card.endsWith('d');

String streetLabel(Street s) => switch (s) {
  Street.idle => 'Warten auf nächste Hand',
  Street.preflop => 'Preflop',
  Street.flop => 'Flop',
  Street.turn => 'Turn',
  Street.river => 'River',
  Street.showdown => 'Showdown',
};

/// Text für eine Aktion im Handverlauf, z. B. "Anna erhöht auf 40".
String describeAction(HandAction a, String name) => switch (a.type) {
  'ante' => '$name zahlt Ante ${formatChips(a.amount)}',
  'smallBlind' => '$name zahlt Small Blind ${formatChips(a.amount)}',
  'bigBlind' => '$name zahlt Big Blind ${formatChips(a.amount)}',
  'fold' => '$name foldet',
  'check' => '$name checkt',
  'call' => '$name geht mit (${formatChips(a.amount)})',
  'bet' => '$name setzt ${formatChips(a.betTo)}',
  'raise' => '$name erhöht auf ${formatChips(a.betTo)}',
  'allin' => '$name geht all-in (${formatChips(a.betTo)})',
  'uncalled' => '${formatChips(a.amount)} gehen an $name zurück',
  _ => '$name: ${a.type}',
};

/// Kurztext der letzten Aktion am Platz ("raise 40" -> "Erhöht 40").
String seatActionLabel(String raw) {
  if (raw.isEmpty) return '';
  final parts = raw.split(' ');
  final amount = parts.length > 1
      ? ' ${formatChips(int.tryParse(parts[1]) ?? 0)}'
      : '';
  return switch (parts.first) {
    'fold' => 'Fold',
    'check' => 'Check',
    'call' => 'Call$amount',
    'bet' => 'Bet$amount',
    'raise' => 'Raise$amount',
    'allin' => 'All-in$amount',
    _ => raw,
  };
}
