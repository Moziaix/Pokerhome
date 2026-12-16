import 'package:flutter_test/flutter_test.dart';
import 'package:pokerhome/features/stats/domain/stats.dart';

SessionResult r(String s, String m, String date, int buyIn, int net) =>
    SessionResult(
        sessionId: s,
        memberId: m,
        playedOn: DateTime.parse(date),
        buyInCents: buyIn,
        netCents: net);

void main() {
  final results = [
    r('s1', 'anna', '2025-11-01', 2000, 3000),
    r('s1', 'ben', '2025-11-01', 4000, -3000),
    r('s2', 'anna', '2026-01-10', 2000, -1000),
    r('s2', 'ben', '2026-01-10', 2000, 1000),
    r('s3', 'anna', '2026-02-10', 2000, 500),
    r('s3', 'ben', '2026-02-10', 2000, -500),
  ];

  test('Rangliste gesamt', () {
    final board = leaderboard(results);
    expect(board.first.memberId, 'anna');
    expect(board.first.netCents, 2500);
    expect(board.first.sessions, 3);
    expect(board.first.winningSessions, 2);
    expect(board.first.bestCents, 3000);
    expect(board.first.worstCents, -1000);
    expect(board.first.history, [3000, 2000, 2500]);
    expect(board.first.roi, closeTo(2500 / 6000 * 100, 0.001));
    expect(board.last.netCents, -2500);
  });

  test('Rangliste nach Jahr', () {
    final board = leaderboard(results, year: 2026);
    expect(board.map((s) => s.memberId), ['ben', 'anna']);
    expect(board.first.netCents, 500);
  });

  test('Jahre', () {
    expect(yearsPlayed(results), [2026, 2025]);
  });
}
