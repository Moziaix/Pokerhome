import 'package:flutter_test/flutter_test.dart';
import 'package:pokerhome/features/blind_timer/domain/blind_structure.dart';

void main() {
  const structure = BlindStructure(
    name: 'Test',
    description: '',
    levels: [
      BlindLevel(small: 25, big: 50, minutes: 10),
      BlindLevel.pause(5),
      BlindLevel(small: 50, big: 100, minutes: 10),
    ],
  );
  final t0 = DateTime(2026, 12, 16, 20);

  test('läuft über Endzeit und wechselt Level samt Pause', () {
    var s = TimerSnapshot.initial(structure).start(t0);
    var (next, changed) = s.tick(t0.add(const Duration(minutes: 9)));
    expect(changed, isFalse);
    expect(next.remaining, const Duration(minutes: 1));

    (next, changed) = s.tick(t0.add(const Duration(minutes: 12)));
    expect(changed, isTrue);
    expect(next.level.isBreak, isTrue);
    expect(next.remaining, const Duration(minutes: 3));
    expect(next.nextBlinds!.big, 100);

    // App war lange im Hintergrund: springt über mehrere Level.
    (next, changed) = s.tick(t0.add(const Duration(minutes: 17)));
    expect(next.levelIndex, 2);
    expect(next.remaining, const Duration(minutes: 8));
  });

  test('stoppt am Ende des letzten Levels', () {
    final s = TimerSnapshot.initial(structure).start(t0);
    final (end, _) = s.tick(t0.add(const Duration(hours: 1)));
    expect(end.running, isFalse);
    expect(end.isLastLevel, isTrue);
    expect(end.remaining, Duration.zero);
  });

  test('Pause hält die Restzeit fest, Start läuft weiter', () {
    var s = TimerSnapshot.initial(structure).start(t0);
    s = s.pause(t0.add(const Duration(minutes: 4)));
    expect(s.running, isFalse);
    expect(s.remaining, const Duration(minutes: 6));
    s = s.start(t0.add(const Duration(hours: 2)));
    final (n, _) = s.tick(t0.add(const Duration(hours: 2, minutes: 1)));
    expect(n.remaining, const Duration(minutes: 5));
  });

  test('Minute plus/minus und Level springen', () {
    var s = TimerSnapshot.initial(structure);
    s = s.adjust(const Duration(minutes: 1), t0);
    expect(s.remaining, const Duration(minutes: 11));
    s = s.adjust(const Duration(minutes: -20), t0);
    expect(s.remaining, Duration.zero);
    s = s.goTo(2, t0);
    expect(s.level.big, 100);
    expect(s.remaining, const Duration(minutes: 10));
  });

  test('Vorlagen sind aufsteigend und JSON-fähig', () {
    for (final p in presetStructures) {
      final blinds = p.levels.where((l) => !l.isBreak).toList();
      for (var i = 1; i < blinds.length; i++) {
        expect(blinds[i].big, greaterThan(blinds[i - 1].big));
      }
      final roundTrip = BlindLevel.fromJson(p.levels.first.toJson());
      expect(roundTrip.big, p.levels.first.big);
      expect(p.withLevelMinutes(12).levels.first.minutes, 12);
    }
  });
}
