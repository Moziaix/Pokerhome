import 'package:intl/intl.dart';

import '../../../core/money.dart';
import 'models.dart';
import 'settlement.dart';

/// Text zum Teilen (z. B. in die WhatsApp-Gruppe) nach einem Abend.
String buildShareText({
  required SessionDetail detail,
  required List<Transfer> transfers,
  required String currency,
}) {
  final names = {for (final p in detail.players) p.memberId: p.name};
  final date = DateFormat(
    'd. M. yyyy',
    'de_AT',
  ).format(detail.session.playedOn);
  final b = StringBuffer()
    ..writeln('♠ ${detail.session.title} – $date')
    ..writeln('Pot: ${formatCents(detail.potCents, currency: currency)}')
    ..writeln();
  final ranked = [...detail.players]
    ..sort((a, b) => (b.netCents ?? 0).compareTo(a.netCents ?? 0));
  for (final p in ranked) {
    b.writeln(
      '${p.name}: ${formatCents(p.netCents ?? 0, currency: currency, signed: true)}',
    );
  }
  b.writeln();
  if (transfers.isEmpty) {
    b.writeln('Niemand muss etwas zahlen.');
  } else {
    b.writeln('Wer zahlt wem:');
    for (final t in transfers) {
      b.writeln(
        '• ${names[t.from]} → ${names[t.to]}: ${formatCents(t.cents, currency: currency)}',
      );
    }
  }
  return b.toString().trimRight();
}
