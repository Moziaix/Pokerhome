import 'dart:async';

import 'package:livekit_client/livekit_client.dart';

/// Sprachchat-Verbindung. Echte Implementierung über LiveKit, in Tests austauschbar.
abstract class VoiceBackend {
  Future<void> connect(String url, String token);
  Future<void> setMicrophoneEnabled(bool enabled);

  /// IDs (= Spieler-IDs) der Personen, die gerade sprechen.
  Stream<Set<String>> get speakers;
  Future<void> disconnect();
}

class LiveKitVoiceBackend implements VoiceBackend {
  Room? _room;
  EventsListener<RoomEvent>? _listener;
  final _speakers = StreamController<Set<String>>.broadcast();

  @override
  Stream<Set<String>> get speakers => _speakers.stream;

  @override
  Future<void> connect(String url, String token) async {
    final room = Room(
      roomOptions: const RoomOptions(
        adaptiveStream: false,
        dynacast: false,
        defaultAudioCaptureOptions: AudioCaptureOptions(
          noiseSuppression: true,
          echoCancellation: true,
          autoGainControl: true,
        ),
      ),
    );
    _room = room;
    _listener = room.createListener()
      ..on<ActiveSpeakersChangedEvent>((e) {
        _speakers.add({for (final p in e.speakers) p.identity});
      })
      ..on<RoomDisconnectedEvent>((_) => _speakers.add(const {}));
    await room.connect(url, token);
  }

  @override
  Future<void> setMicrophoneEnabled(bool enabled) async {
    await _room?.localParticipant?.setMicrophoneEnabled(enabled);
  }

  @override
  Future<void> disconnect() async {
    final room = _room;
    _room = null;
    await _listener?.dispose();
    _listener = null;
    await room?.disconnect();
    await room?.dispose();
  }
}
