import 'package:intl/intl.dart';

/// Geldbeträge werden überall als ganze Cent (int) geführt.
String formatCents(int cents, {String currency = 'EUR', bool signed = false}) {
  final f = NumberFormat.simpleCurrency(locale: 'de_AT', name: currency);
  final text = f.format(cents / 100);
  if (signed && cents > 0) return '+$text';
  return text;
}

/// Parst Eingaben wie "20", "20,5", "20.50", "€ 20,-" zu Cent. Null bei Unsinn.
int? parseEuroToCents(String input) {
  var s = input.trim().replaceAll('€', '').replaceAll(' ', '');
  if (s.endsWith(',-')) s = s.substring(0, s.length - 2);
  s = s.replaceAll(',', '.');
  if (s.isEmpty) return null;
  final value = double.tryParse(s);
  if (value == null || value < 0) return null;
  return (value * 100).round();
}
