import 'dart:async';

import 'package:colyseus/colyseus.dart';

import '../../../core/config.dart';
import '../domain/models.dart';
import 'table_connection.dart';

/// Echte Verbindung über das Colyseus-Flutter-SDK.
Future<TableConnection> connectColyseus(
  JoinOptions options,
  String accessToken,
) async {
  final client = ColyseusClient(AppConfig.gameServerUrl);
  client.auth.token = accessToken;
  try {
    final room = await client.joinOrCreate(
      options.roomName,
      options: options.toJson(),
    );
    return _ColyseusTableConnection(client, room);
  } catch (_) {
    client.dispose();
    rethrow;
  }
}

class _ColyseusTableConnection implements TableConnection {
  _ColyseusTableConnection(this._client, this._room) {
    _subs.add(
      _room.onStateChange.listen((state) {
        final json = schemaToJson(state);
        if (json is Map<String, dynamic>) {
          _snapshots.add(TableSnapshot.fromJson(json));
        }
      }),
    );
    for (final type in serverMessageTypes) {
      _subs.add(
        _room.onMessage(type).listen((data) {
          _messages.add((type: type, data: data));
        }),
      );
    }
    _subs.add(_room.onLeave.listen((_) => _finish()));
    _subs.add(
      _room.onError.listen((e) {
        _messages.add((type: 'error', data: {'message': e.toString()}));
      }),
    );
    final current = _room.state;
    if (current != null) {
      final json = schemaToJson(current);
      if (json is Map<String, dynamic>) {
        scheduleMicrotask(() => _snapshots.add(TableSnapshot.fromJson(json)));
      }
    }
  }

  final ColyseusClient _client;
  final ColyseusRoom _room;
  final _subs = <StreamSubscription>[];
  final _snapshots = StreamController<TableSnapshot>.broadcast();
  final _messages = StreamController<ServerMessage>.broadcast();
  final _closed = Completer<void>();

  @override
  Stream<TableSnapshot> get snapshots => _snapshots.stream;

  @override
  Stream<ServerMessage> get messages => _messages.stream;

  @override
  Future<void> get closed => _closed.future;

  @override
  void send(String type, [Object? data]) => _room.send(type, data);

  @override
  Future<void> leave() async {
    await _room.leave();
    _finish();
  }

  void _finish() {
    if (_closed.isCompleted) return;
    for (final s in _subs) {
      s.cancel();
    }
    _snapshots.close();
    _messages.close();
    _room.dispose();
    _client.dispose();
    _closed.complete();
  }
}

/// Wandelt den dekodierten Colyseus-Zustand in normale Dart-Maps/Listen um.
dynamic schemaToJson(dynamic v) {
  if (v is SchemaInstance) {
    return <String, dynamic>{
      for (final name in v.fieldNames) name: schemaToJson(v[name]),
    };
  }
  if (v is SchemaMap) {
    return <String, dynamic>{
      for (final e in v.entries) e.key: schemaToJson(e.value),
    };
  }
  if (v is SchemaArray) return [for (final x in v.values) schemaToJson(x)];
  return v;
}
