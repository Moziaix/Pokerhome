import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:pokerhome/features/home_game/domain/settlement.dart';

void main() {
  void expectBalanced(Map<String, int> nets, List<Transfer> transfers) {
    final got = {for (final k in nets.keys) k: 0};
    for (final t in transfers) {
      expect(t.cents, greaterThan(0));
      expect(t.from, isNot(t.to));
      got[t.from] = got[t.from]! - t.cents;
      got[t.to] = got[t.to]! + t.cents;
    }
    expect(got, nets);
  }

  test('niemand gewinnt oder verliert', () {
    expect(settle({'a': 0, 'b': 0}), isEmpty);
  });

  test('ein Verlierer, ein Gewinner', () {
    expect(settle({'a': -3000, 'b': 3000}), [
      const Transfer(from: 'a', to: 'b', cents: 3000),
    ]);
  });

  test('exakte Paare werden direkt verrechnet', () {
    final nets = {'a': -2000, 'b': -500, 'c': 500, 'd': 2000};
    final t = settle(nets);
    expect(t, hasLength(2));
    expectBalanced(nets, t);
  });

  test('typischer Abend mit 6 Spielern braucht höchstens 5 Überweisungen', () {
    final nets = {
      'anna': 4550,
      'ben': -2000,
      'chris': -4000,
      'dora': 1450,
      'emil': 0,
      'fritz': 0,
    };
    final t = settle(nets);
    expectBalanced(nets, t);
    expect(t.length, lessThanOrEqualTo(3));
  });

  test('Summe ungleich 0 wirft Fehler', () {
    expect(() => settle({'a': -100, 'b': 50}), throwsArgumentError);
  });

  test('Zufallstests: immer ausgeglichen und höchstens n-1 Überweisungen', () {
    final rnd = Random(42);
    for (var run = 0; run < 500; run++) {
      final n = 2 + rnd.nextInt(9);
      final nets = <String, int>{};
      var sum = 0;
      for (var i = 0; i < n - 1; i++) {
        final v = (rnd.nextInt(200) - 100) * 50;
        nets['p$i'] = v;
        sum += v;
      }
      nets['p${n - 1}'] = -sum;
      final t = settle(nets);
      expectBalanced(nets, t);
      expect(t.length, lessThanOrEqualTo(n - 1));
    }
  });
}
