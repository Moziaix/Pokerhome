import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../domain/blind_structure.dart';

/// Globaler Timer, damit er beim Tab-Wechsel weiterläuft.
final blindTimerProvider =
    NotifierProvider<BlindTimerController, TimerSnapshot>(
      BlindTimerController.new,
    );

class BlindTimerController extends Notifier<TimerSnapshot> {
  Timer? _ticker;

  /// Für Tests überschreibbar.
  DateTime Function() clock = DateTime.now;

  @override
  TimerSnapshot build() {
    ref.onDispose(() => _ticker?.cancel());
    return TimerSnapshot.initial(presetStructures[1]);
  }

  void selectStructure(BlindStructure s) {
    _stopTicker();
    state = TimerSnapshot.initial(s);
  }

  void toggle() => state.running ? pause() : start();

  void start() {
    state = state.start(clock());
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) => _tick());
    _setWakelock(true);
  }

  void pause() {
    state = state.pause(clock());
    _stopTicker();
  }

  void next() => state = state.goTo(state.levelIndex + 1, clock());
  void previous() => state = state.goTo(state.levelIndex - 1, clock());
  void addMinute() => state = state.adjust(const Duration(minutes: 1), clock());
  void subtractMinute() =>
      state = state.adjust(const Duration(minutes: -1), clock());

  void jumpTo(int index) => state = state.goTo(index, clock());

  void reset() {
    _stopTicker();
    state = TimerSnapshot.initial(state.structure);
  }

  void _tick() {
    final (next, changed) = state.tick(clock());
    state = next;
    if (changed) {
      HapticFeedback.heavyImpact();
      SystemSound.play(SystemSoundType.alert);
    }
    if (!next.running) _stopTicker();
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
    _setWakelock(false);
  }

  void _setWakelock(bool on) {
    // Auf Plattformen ohne Wakelock (z. B. Tests) einfach ignorieren.
    unawaited(
      (on ? WakelockPlus.enable() : WakelockPlus.disable()).catchError(
        (Object _) {},
      ),
    );
  }
}
