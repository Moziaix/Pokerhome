import { describe, expect, it } from "vitest";
import { computeStandings, GameResult, LeagueConfig, pointsFor, seasonAwards } from "../src/league/index.js";

const cfg: LeagueConfig = {
  seasonId: "s1", name: "Saison 2027", startsAt: "2027-01-01", endsAt: "2027-12-31",
  formula: "f1", bestOf: 0, knockoutBonus: 0, participationPoints: 0,
};

const game = (id: string, date: string, order: string[]): GameResult => ({
  gameId: id, playedAt: date, kind: "homegame",
  standings: order.map((p, i) => ({ playerId: p, place: i + 1 })),
});

describe("Liga", () => {
  it("Punkteformeln", () => {
    expect(pointsFor(1, 6, "f1")).toBe(25);
    expect(pointsFor(6, 6, "linear")).toBe(1);
    expect(pointsFor(1, 9, "sqrt")).toBe(30);
    expect(pointsFor(7, 6, "f1")).toBe(0);
  });
  it("Tabelle summiert und sortiert", () => {
    const rows = computeStandings(cfg, [
      game("g1", "2027-01-10", ["a", "b", "c"]),
      game("g2", "2027-02-10", ["b", "a", "c"]),
      game("g3", "2027-03-10", ["a", "c", "b"]),
    ]);
    expect(rows.map((r) => [r.playerId, r.points, r.rank])).toEqual([["a", 68, 1], ["b", 58, 2], ["c", 48, 3]]);
  });
  it("ignoriert Spiele außerhalb der Saison", () => {
    const rows = computeStandings(cfg, [game("g0", "2026-12-31", ["c", "a"]), game("g1", "2027-01-10", ["a", "c"])]);
    expect(rows[0].playerId).toBe("a");
    expect(rows[0].gamesPlayed).toBe(1);
  });
  it("Best-of zählt nur die besten Abende", () => {
    const rows = computeStandings({ ...cfg, bestOf: 1 }, [
      game("g1", "2027-01-10", ["a", "b"]),
      game("g2", "2027-02-10", ["a", "b"]),
    ]);
    expect(rows[0].points).toBe(25);
    expect(rows[0].countedGames).toBe(1);
  });
  it("Gleichstand im Spiel teilt Punkte", () => {
    const rows = computeStandings(cfg, [{
      gameId: "g", playedAt: "2027-05-05", kind: "homegame",
      standings: [{ playerId: "a", place: 1 }, { playerId: "b", place: 1 }, { playerId: "c", place: 3 }],
    }]);
    expect(rows.find((r) => r.playerId === "a")!.points).toBe(21.5);
    expect(rows[0].rank).toBe(1);
    expect(rows[1].rank).toBe(1);
  });
  it("Knockout- und Teilnahmepunkte, Auszeichnungen", () => {
    const rows = computeStandings({ ...cfg, knockoutBonus: 2, participationPoints: 1 }, [{
      gameId: "g", playedAt: "2027-05-05", kind: "tournament",
      standings: [{ playerId: "a", place: 1, knockouts: 3 }, { playerId: "b", place: 2 }],
    }]);
    expect(rows[0].points).toBe(25 + 1 + 6);
    expect(seasonAwards(rows).map((a) => a.title)).toContain("Kopfgeldjäger (meiste Knockouts)");
  });
});
