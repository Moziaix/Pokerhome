/// Blind-Strukturen und die reine Timer-Logik (ohne Flutter).
library;

class BlindLevel {
  const BlindLevel({
    required this.small,
    required this.big,
    this.ante = 0,
    required this.minutes,
    this.isBreak = false,
  });

  const BlindLevel.pause(this.minutes)
    : small = 0,
      big = 0,
      ante = 0,
      isBreak = true;

  final int small;
  final int big;
  final int ante;
  final int minutes;
  final bool isBreak;

  Duration get duration => Duration(minutes: minutes);

  String get label {
    if (isBreak) return 'Pause';
    final base = '$small / $big';
    return ante > 0 ? '$base  (Ante $ante)' : base;
  }

  BlindLevel copyWith({int? minutes}) => BlindLevel(
    small: small,
    big: big,
    ante: ante,
    minutes: minutes ?? this.minutes,
    isBreak: isBreak,
  );

  /// Format wie in `blind_structures.levels`.
  Map<String, dynamic> toJson() => {
    'small': small,
    'big': big,
    'ante': ante,
    'minutes': minutes,
    'is_break': isBreak,
  };

  factory BlindLevel.fromJson(Map<String, dynamic> j) => BlindLevel(
    small: (j['small'] as num?)?.toInt() ?? 0,
    big: (j['big'] as num?)?.toInt() ?? 0,
    ante: (j['ante'] as num?)?.toInt() ?? 0,
    minutes: (j['minutes'] as num).toInt(),
    isBreak: j['is_break'] as bool? ?? false,
  );
}

class BlindStructure {
  const BlindStructure({
    required this.name,
    required this.description,
    required this.levels,
  });

  final String name;
  final String description;
  final List<BlindLevel> levels;

  /// Alle Level (ohne Pausen) auf dieselbe Dauer setzen.
  BlindStructure withLevelMinutes(int minutes) => BlindStructure(
    name: name,
    description: description,
    levels: [
      for (final l in levels) l.isBreak ? l : l.copyWith(minutes: minutes),
    ],
  );

  Duration get totalDuration =>
      levels.fold(Duration.zero, (sum, l) => sum + l.duration);
}

List<BlindLevel> _levels(
  List<List<int>> blinds,
  int minutes, {
  int breakEvery = 4,
  int breakMinutes = 10,
}) {
  final out = <BlindLevel>[];
  for (var i = 0; i < blinds.length; i++) {
    final b = blinds[i];
    out.add(
      BlindLevel(
        small: b[0],
        big: b[1],
        ante: b.length > 2 ? b[2] : 0,
        minutes: minutes,
      ),
    );
    if ((i + 1) % breakEvery == 0 && i != blinds.length - 1) {
      out.add(BlindLevel.pause(breakMinutes));
    }
  }
  return out;
}

/// Vorlagen für typische Heimturniere (Startstack in Klammern).
final presetStructures = <BlindStructure>[
  BlindStructure(
    name: 'Schnell',
    description: 'ca. 2 Std., Startstack 5.000, 10-Min.-Level',
    levels: _levels(
      [
        [25, 50],
        [50, 100],
        [75, 150],
        [100, 200],
        [150, 300],
        [200, 400],
        [300, 600],
        [400, 800],
        [500, 1000],
        [700, 1400],
        [1000, 2000],
        [1500, 3000],
      ],
      10,
      breakMinutes: 5,
    ),
  ),
  BlindStructure(
    name: 'Standard',
    description: 'ca. 3–4 Std., Startstack 10.000, 15-Min.-Level',
    levels: _levels([
      [25, 50],
      [50, 100],
      [75, 150],
      [100, 200],
      [150, 300],
      [200, 400],
      [250, 500, 50],
      [300, 600, 75],
      [400, 800, 100],
      [500, 1000, 100],
      [700, 1400, 200],
      [1000, 2000, 300],
      [1500, 3000, 400],
      [2000, 4000, 500],
    ], 15),
  ),
  BlindStructure(
    name: 'Lang',
    description: 'ca. 5 Std., Startstack 20.000, 20-Min.-Level',
    levels: _levels([
      [25, 50],
      [50, 100],
      [75, 150],
      [100, 200],
      [125, 250],
      [150, 300],
      [200, 400],
      [250, 500, 50],
      [300, 600, 75],
      [400, 800, 100],
      [500, 1000, 100],
      [600, 1200, 200],
      [800, 1600, 200],
      [1000, 2000, 300],
      [1500, 3000, 400],
    ], 20),
  ),
];

/// Zustand des Timers. Läuft über eine Endzeit statt Ticks, damit nichts
/// driftet, wenn die App im Hintergrund war.
class TimerSnapshot {
  const TimerSnapshot({
    required this.structure,
    required this.levelIndex,
    required this.remaining,
    required this.running,
    this.levelEndsAt,
  });

  factory TimerSnapshot.initial(BlindStructure s) => TimerSnapshot(
    structure: s,
    levelIndex: 0,
    remaining: s.levels.first.duration,
    running: false,
  );

  final BlindStructure structure;
  final int levelIndex;

  /// Restzeit; bei laufendem Timer der Stand zum Zeitpunkt der Berechnung.
  final Duration remaining;
  final bool running;
  final DateTime? levelEndsAt;

  BlindLevel get level => structure.levels[levelIndex];
  BlindLevel? get nextLevel => levelIndex + 1 < structure.levels.length
      ? structure.levels[levelIndex + 1]
      : null;
  bool get isLastLevel => nextLevel == null;

  /// Nächstes echtes Level (überspringt Pausen) für die "Danach"-Anzeige.
  BlindLevel? get nextBlinds {
    for (var i = levelIndex + 1; i < structure.levels.length; i++) {
      if (!structure.levels[i].isBreak) return structure.levels[i];
    }
    return null;
  }

  TimerSnapshot start(DateTime now) =>
      running ? this : _copy(running: true, levelEndsAt: now.add(remaining));

  TimerSnapshot pause(DateTime now) => !running
      ? this
      : _copy(running: false, remaining: _left(now), clearEnd: true);

  TimerSnapshot goTo(int index, DateTime now) {
    final i = index.clamp(0, structure.levels.length - 1);
    final d = structure.levels[i].duration;
    return TimerSnapshot(
      structure: structure,
      levelIndex: i,
      remaining: d,
      running: running,
      levelEndsAt: running ? now.add(d) : null,
    );
  }

  /// Verschiebt die Restzeit (z. B. +1 Minute).
  TimerSnapshot adjust(Duration delta, DateTime now) {
    final left = _left(now) + delta;
    final clamped = left.isNegative ? Duration.zero : left;
    return _copy(
      remaining: clamped,
      levelEndsAt: running ? now.add(clamped) : null,
    );
  }

  /// Rechnet den Zustand auf [now] vor; wechselt automatisch ins nächste Level.
  /// Gibt zusätzlich zurück, ob ein Levelwechsel passiert ist.
  (TimerSnapshot, bool) tick(DateTime now) {
    if (!running) return (this, false);
    var s = this;
    var changed = false;
    while (s.running && !now.isBefore(s.levelEndsAt!)) {
      if (s.isLastLevel) {
        return (
          s._copy(remaining: Duration.zero, running: false, clearEnd: true),
          changed,
        );
      }
      final overshootStart = s.levelEndsAt!;
      final next = s.levelIndex + 1;
      final d = s.structure.levels[next].duration;
      s = TimerSnapshot(
        structure: s.structure,
        levelIndex: next,
        remaining: d,
        running: true,
        levelEndsAt: overshootStart.add(d),
      );
      changed = true;
    }
    return (s._copy(remaining: s._left(now)), changed);
  }

  Duration _left(DateTime now) {
    if (!running || levelEndsAt == null) return remaining;
    final d = levelEndsAt!.difference(now);
    return d.isNegative ? Duration.zero : d;
  }

  TimerSnapshot _copy({
    Duration? remaining,
    bool? running,
    DateTime? levelEndsAt,
    bool clearEnd = false,
  }) => TimerSnapshot(
    structure: structure,
    levelIndex: levelIndex,
    remaining: remaining ?? this.remaining,
    running: running ?? this.running,
    levelEndsAt: clearEnd ? null : (levelEndsAt ?? this.levelEndsAt),
  );
}
