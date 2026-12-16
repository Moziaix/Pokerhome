/// Abrechnung "wer zahlt wem" mit möglichst wenigen Überweisungen.
///
/// Reine Dart-Logik ohne Flutter/Supabase, damit sie gut testbar ist.
library;

class Transfer {
  const Transfer({required this.from, required this.to, required this.cents});

  final String from;
  final String to;
  final int cents;

  @override
  bool operator ==(Object other) =>
      other is Transfer &&
      other.from == from &&
      other.to == to &&
      other.cents == cents;

  @override
  int get hashCode => Object.hash(from, to, cents);

  @override
  String toString() => '$from -> $to: $cents';
}

/// Berechnet Überweisungen aus den Netto-Ergebnissen (`id -> Gewinn in Cent`,
/// Verlust negativ). Die Summe aller Ergebnisse muss 0 sein.
///
/// Vorgehen: Zuerst werden Paare mit exakt gleichem Gewinn/Verlust direkt
/// verrechnet (spart Überweisungen), dann gleicht der größte Verlierer jeweils
/// den größten Gewinner aus. Das liefert höchstens `n - 1` Überweisungen und
/// in der Praxis fast immer die minimale Anzahl.
List<Transfer> settle(Map<String, int> netById) {
  final total = netById.values.fold<int>(0, (a, b) => a + b);
  if (total != 0) {
    throw ArgumentError('Ergebnisse gehen nicht auf (Differenz $total Cent)');
  }

  final debtors = <_Balance>[];
  final creditors = <_Balance>[];
  final ids = netById.keys.toList()..sort();
  for (final id in ids) {
    final net = netById[id]!;
    if (net < 0) debtors.add(_Balance(id, -net));
    if (net > 0) creditors.add(_Balance(id, net));
  }

  final result = <Transfer>[];

  // 1) Exakte Paare.
  for (final d in debtors) {
    final match = creditors.where((c) => c.amount == d.amount && c.amount > 0);
    if (match.isNotEmpty) {
      final c = match.first;
      result.add(Transfer(from: d.id, to: c.id, cents: d.amount));
      c.amount = 0;
      d.amount = 0;
    }
  }

  // 2) Greedy: größter Schuldner an größten Gläubiger.
  while (true) {
    debtors.removeWhere((b) => b.amount == 0);
    creditors.removeWhere((b) => b.amount == 0);
    if (debtors.isEmpty || creditors.isEmpty) break;
    debtors.sort(_byAmountDesc);
    creditors.sort(_byAmountDesc);
    final d = debtors.first;
    final c = creditors.first;
    final pay = d.amount < c.amount ? d.amount : c.amount;
    result.add(Transfer(from: d.id, to: c.id, cents: pay));
    d.amount -= pay;
    c.amount -= pay;
  }
  return result;
}

int _byAmountDesc(_Balance a, _Balance b) {
  final byAmount = b.amount.compareTo(a.amount);
  return byAmount != 0 ? byAmount : a.id.compareTo(b.id);
}

class _Balance {
  _Balance(this.id, this.amount);
  final String id;
  int amount;
}
