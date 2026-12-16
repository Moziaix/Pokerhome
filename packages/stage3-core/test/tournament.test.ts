import { describe, expect, it } from "vitest";
import { balanceTables, distributePrizePool, generateBlindStructure, levelAt, payoutPercentages, seatPlayers, Tournament } from "../src/tournament/index.js";
import { seededRng } from "../src/quiz/generators.js";

describe("Blind-Struktur", () => {
  const s = generateBlindStructure({ startingStack: 10000, players: 8, targetMinutes: 120, withAnte: true, breakEveryLevels: 4 });
  it("Blinds steigen streng", () => {
    for (let i = 1; i < s.length; i++) expect(s[i].bigBlind).toBeGreaterThan(s[i - 1].bigBlind);
  });
  it("SB = BB/2 und Ante ab Level 4", () => {
    for (const l of s) expect(l.smallBlind * 2).toBe(l.bigBlind);
    expect(s[0].ante).toBe(0);
    expect(s[4].ante).toBeGreaterThan(0);
  });
  it("erreicht ca. Gesamtstack/10 zur Zieldauer", () => {
    const at = levelAt(s, 120).level.bigBlind;
    expect(at).toBeGreaterThan(4000);
    expect(at).toBeLessThan(16000);
  });
  it("levelAt kennt Pausen", () => {
    const pauseStart = s.slice(0, 4).reduce((t, l) => t + l.minutes, 0);
    expect(levelAt(s, pauseStart + 1).onBreak).toBe(true);
    expect(levelAt(s, 0).level.level).toBe(1);
  });
});

describe("Auszahlung", () => {
  it.each([2, 5, 9, 15, 25, 60, 200])("Summe 100 %% bei %i Spielern", (n) => {
    const p = payoutPercentages(n);
    expect(p.reduce((a, b) => a + b, 0)).toBeCloseTo(100, 5);
    for (let i = 1; i < p.length; i++) expect(p[i]).toBeLessThanOrEqual(p[i - 1]);
  });
  it("verteilt alle Chips", () => {
    expect(distributePrizePool(1001, [50, 30, 20]).reduce((a, b) => a + b, 0)).toBe(1001);
  });
});

describe("Tische", () => {
  const ids = Array.from({ length: 20 }, (_, i) => `p${i}`);
  it("verteilt gleichmäßig", () => {
    const t = seatPlayers(ids, 9, seededRng(1));
    expect(t.map((x) => x.playerIds.length).sort()).toEqual([6, 7, 7]);
  });
  it("legt Tische zusammen, wenn möglich", () => {
    const tables = [
      { tableId: "T1", playerIds: ["a", "b", "c", "d"] },
      { tableId: "T2", playerIds: ["e", "f", "g"] },
      { tableId: "T3", playerIds: ["h", "i"] },
    ];
    const r = balanceTables(tables, 9);
    expect(r.tables).toHaveLength(1);
    expect(r.tables[0].playerIds).toHaveLength(9);
    expect(r.moves).toHaveLength(5);
  });
  it("gleicht aus (Differenz ≤ 1)", () => {
    const r = balanceTables([
      { tableId: "T1", playerIds: ["a", "b", "c", "d", "e", "f", "g", "h"] },
      { tableId: "T2", playerIds: ["i", "j", "k", "l", "m"] },
    ], 9);
    const sizes = r.tables.map((t) => t.playerIds.length);
    expect(Math.max(...sizes) - Math.min(...sizes)).toBeLessThanOrEqual(1);
    expect(r.moves).toHaveLength(1);
  });
});

describe("Turnier", () => {
  const structure = generateBlindStructure({ startingStack: 1000, players: 4, targetMinutes: 60 });
  const make = (rebuyUntilLevel = 0) =>
    new Tournament({ id: "t", name: "Freitagsturnier", startingStack: 1000, buyIn: 100, structure, maxPerTable: 9, rebuyUntilLevel, maxRebuysPerPlayer: 1 });

  it("vergibt Plätze und endet", () => {
    const t = make();
    ["a", "b", "c", "d"].forEach((p) => t.register(p));
    t.start(0);
    expect(t.onPlayerBusted("d", 60000)).toBe("eliminated");
    t.onPlayerBusted("c", 120000);
    t.onPlayerBusted("b", 180000);
    expect(t.status).toBe("finished");
    expect(t.results().map((r) => [r.playerId, r.place, r.prize])).toEqual([["a", 1, 400], ["b", 2, 0], ["c", 3, 0], ["d", 4, 0]]);
  });
  it("bietet Rebuy an und erhöht Preispool", () => {
    const t = make(2);
    ["a", "b", "c", "d"].forEach((p) => t.register(p));
    t.start(0);
    expect(t.onPlayerBusted("d", 1000)).toBe("rebuy-offered");
    expect(t.rebuy("d", 1000)).toBe(1000);
    expect(t.prizePool()).toBe(500);
    expect(t.onPlayerBusted("d", 2000)).toBe("eliminated"); // max 1 Rebuy
  });
  it("gleichzeitiges Ausscheiden: größerer Stack platziert besser", () => {
    const t = make();
    ["a", "b", "c", "d"].forEach((p) => t.register(p));
    t.start(0);
    t.onPlayersBustedSameHand([{ playerId: "c", chipsAtHandStart: 500 }, { playerId: "d", chipsAtHandStart: 200 }], 0);
    expect(t.entries.get("d")!.place).toBe(4);
    expect(t.entries.get("c")!.place).toBe(3);
  });
  it("braucht mindestens 2 Spieler", () => {
    const t = make();
    t.register("a");
    expect(() => t.start(0)).toThrow();
  });
});
