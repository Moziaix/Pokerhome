import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../online_table/state/table_controller.dart';
import '../data/voice_backend.dart';

enum VoiceStatus { off, connecting, on }

class VoiceState {
  const VoiceState({
    this.status = VoiceStatus.off,
    this.micOn = false,
    this.speaking = const {},
    this.error,
  });

  final VoiceStatus status;

  /// Mikrofon an (sonst nur zuhören). Startet immer stumm.
  final bool micOn;

  /// Spieler-IDs, die gerade sprechen.
  final Set<String> speaking;
  final String? error;

  VoiceState copyWith({
    VoiceStatus? status,
    bool? micOn,
    Set<String>? speaking,
    String? Function()? error,
  }) => VoiceState(
    status: status ?? this.status,
    micOn: micOn ?? this.micOn,
    speaking: speaking ?? this.speaking,
    error: error != null ? error() : this.error,
  );
}

/// Wie die App den Sprachchat aufbaut. In Tests überschreibbar.
final voiceBackendFactoryProvider = Provider<VoiceBackend Function()>(
  (ref) => LiveKitVoiceBackend.new,
);

final voiceProvider = NotifierProvider<VoiceController, VoiceState>(
  VoiceController.new,
);

/// Sprachchat am Online-Tisch (Stufe 3). Das Token kommt vom Spielserver,
/// der weiß, wer an diesem Tisch sitzen darf.
class VoiceController extends Notifier<VoiceState> {
  VoiceBackend? _backend;
  StreamSubscription<Set<String>>? _sub;

  @override
  VoiceState build() {
    ref.onDispose(_teardown);
    // Tisch verlassen = Sprachchat aus
    ref.listen(onlineTableProvider.select((s) => s.status), (_, status) {
      if (status != ConnectionStatus.connected) leave();
    });
    return const VoiceState();
  }

  Future<void> join() async {
    if (state.status != VoiceStatus.off) return;
    state = const VoiceState(status: VoiceStatus.connecting);
    try {
      final creds = await ref
          .read(onlineTableProvider.notifier)
          .requestVoiceToken();
      final backend = ref.read(voiceBackendFactoryProvider)();
      _backend = backend;
      _sub = backend.speakers.listen(
        (ids) => state = state.copyWith(speaking: ids),
      );
      await backend.connect(creds.url, creds.token);
      await backend.setMicrophoneEnabled(false);
      state = state.copyWith(status: VoiceStatus.on, micOn: false);
    } catch (e) {
      await _teardown();
      state = VoiceState(error: _message(e));
    }
  }

  Future<void> toggleMic() async {
    final b = _backend;
    if (b == null || state.status != VoiceStatus.on) return;
    final next = !state.micOn;
    try {
      await b.setMicrophoneEnabled(next);
      state = state.copyWith(micOn: next);
    } catch (e) {
      state = state.copyWith(
        error: () => 'Mikrofon nicht verfügbar: ${_message(e)}',
      );
    }
  }

  Future<void> leave() async {
    if (state.status == VoiceStatus.off && _backend == null) return;
    await _teardown();
    state = const VoiceState();
  }

  void clearError() => state = state.copyWith(error: () => null);

  Future<void> _teardown() async {
    await _sub?.cancel();
    _sub = null;
    final b = _backend;
    _backend = null;
    await b?.disconnect();
  }

  static String _message(Object e) {
    final s = e.toString();
    return s.replaceFirst(RegExp(r'^(Bad state|StateError|Exception): ?'), '');
  }
}
