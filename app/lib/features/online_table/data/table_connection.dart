import 'dart:async';

import '../domain/models.dart';
import 'colyseus_connector_stub.dart'
    if (dart.library.ffi) 'colyseus_connector.dart'
    as impl;

/// Optionen beim Beitritt (siehe server/README.md). Nur Spielgeld.
class JoinOptions {
  const JoinOptions({
    this.groupId,
    this.smallBlind = 5,
    this.bigBlind = 10,
    this.startingStack = 1000,
    this.maxSeats = 6,
    this.turnSeconds = 30,
  });

  final String? groupId;
  final int smallBlind;
  final int bigBlind;
  final int startingStack;
  final int maxSeats;
  final int turnSeconds;

  Map<String, dynamic> toJson() => {
    if (groupId != null) 'groupId': groupId,
    'smallBlind': smallBlind,
    'bigBlind': bigBlind,
    'startingStack': startingStack,
    'maxSeats': maxSeats,
    'turnSeconds': turnSeconds,
  };
}

/// Nachricht vom Server (Typ + Inhalt), z. B. ("holeCards", ["As","Kd"]).
typedef ServerMessage = ({String type, dynamic data});

/// Verbindung zu einem Online-Tisch. In Tests durch eine Fake-Implementierung ersetzbar.
abstract class TableConnection {
  Stream<TableSnapshot> get snapshots;
  Stream<ServerMessage> get messages;

  /// Meldet das Ende der Verbindung (Code vom Server bzw. -1 bei Fehler).
  Future<void> get closed;
  void send(String type, [Object? data]);
  Future<void> leave();
}

typedef TableConnector = Future<TableConnection> Function(
  JoinOptions options,
  String accessToken,
);

/// Echte Verbindung über das Colyseus-Flutter-SDK (nicht im Web verfügbar).
Future<TableConnection> connectColyseus(
  JoinOptions options,
  String accessToken,
) => impl.connectColyseus(options, accessToken);

/// Der Server sendet diese Nachrichtentypen (siehe server/README.md).
const serverMessageTypes = [
  'holeCards',
  'yourTurn',
  'action',
  'showdown',
  'potAwarded',
  'handEnded',
  'busted',
  'history',
  'stats',
  'error',
];
