import 'table_connection.dart';

/// Im Browser gibt es (noch) keinen Colyseus-Client für Flutter.
Future<TableConnection> connectColyseus(
  JoinOptions options,
  String accessToken,
) async => throw UnsupportedError(
  'Der Online-Tisch ist im Browser noch nicht verfügbar, bitte die Handy-App nutzen.',
);
