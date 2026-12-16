import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pokerhome/core/money.dart';

void main() {
  setUpAll(() => initializeDateFormatting('de_AT'));

  test('parseEuroToCents', () {
    expect(parseEuroToCents('20'), 2000);
    expect(parseEuroToCents('20,5'), 2050);
    expect(parseEuroToCents('€ 20,-'), 2000);
    expect(parseEuroToCents('12.34'), 1234);
    expect(parseEuroToCents('abc'), isNull);
    expect(parseEuroToCents('-5'), isNull);
  });

  test('formatCents', () {
    expect(formatCents(2050), contains('20,50'));
    expect(formatCents(500, signed: true), startsWith('+'));
  });
}
