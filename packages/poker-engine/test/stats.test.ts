import { describe, expect, it } from "vitest";
import { computeStats, leaderboard, redactHistory, summarizeHistory } from "../src/index.js";
import { makeTable, stackDeck } from "./helpers.js";

describe("Handverlauf und Statistik", () => {
  function playTwoHands() {
    const { table } = makeTable([1000, 1000, 1000]);
    // Hand 1: p0 raist, alle folden
    table.startHand();
    table.act("p0", { type: "raise", amount: 30 });
    table.act("p1", { type: "fold" });
    table.act("p2", { type: "fold" });
    const h1 = table.lastHand!;
    // Hand 2: Button p1, SB p2, BB p0; Ausgabe p2, p0, p1
    table.startHand(stackDeck([["2c", "7d"], ["Ah", "Ad"], ["Kc", "Kd"]], ["2s", "8h", "9c", "Jd", "3s"]));
    table.act("p1", { type: "call" });
    table.act("p2", { type: "fold" });
    table.act("p0", { type: "check" });
    for (let i = 0; i < 3; i++) {
      table.act("p0", { type: "check" });
      table.act("p1", { type: "check" });
    }
    return [h1, table.lastHand!];
  }

  it("zeichnet Aktionen, Board und Ergebnis auf", () => {
    const [h1, h2] = playTwoHands();
    expect(h1.actions.map((a) => a.type)).toEqual(["smallBlind", "bigBlind", "raise", "fold", "fold", "uncalled"]);
    expect(h2.board).toEqual(["2s", "8h", "9c", "Jd", "3s"]);
    expect(h2.showdown.map((s) => s.playerId).sort()).toEqual(["p0", "p1"]);
    expect(summarizeHistory(h2)).toBe("Hand #2: Spieler 0 gewinnt 25 mit Ein Paar");
  });

  it("versteckt fremde Karten, die nicht gezeigt wurden", () => {
    const [h1, h2] = playTwoHands();
    const r1 = redactHistory(h1, "p1");
    expect(r1.players.find((p) => p.playerId === "p1")!.holeCards).toHaveLength(2);
    expect(r1.players.find((p) => p.playerId === "p0")!.holeCards).toEqual([]);
    const r2 = redactHistory(h2, "p2");
    expect(r2.players.find((p) => p.playerId === "p0")!.holeCards).toEqual(["Ah", "Ad"]);
  });

  it("berechnet VPIP, PFR, Showdowns und Bilanz", () => {
    const hands = playTwoHands();
    const stats = computeStats(hands);
    const p0 = stats.get("p0")!;
    expect(p0.handsPlayed).toBe(2);
    expect(p0.handsWon).toBe(2);
    expect(p0.vpipHands).toBe(1);
    expect(p0.pfrHands).toBe(1);
    expect(p0.showdownsSeen).toBe(1);
    expect(p0.showdownsWon).toBe(1);
    expect(p0.netChips).toBe(15 + 15);
    const p1 = stats.get("p1")!;
    expect(p1.vpipHands).toBe(1);
    expect(p1.pfrHands).toBe(0);
    expect(p1.netChips).toBe(-5 - 10);
    expect(leaderboard(hands)[0].playerId).toBe("p0");
  });
});
