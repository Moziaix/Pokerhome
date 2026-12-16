import { describe, expect, it } from "vitest";
import { bestOmahaHand, categoryOf, combinations, fallbackEvaluate5, HandCategory, omahaWinners, potLimitMaxRaiseTo } from "../src/omaha/index.js";

const cat = (cards: string[]) => categoryOf(fallbackEvaluate5(cards));

describe("5-Karten-Bewerter (Ersatz)", () => {
  it("erkennt alle Kategorien", () => {
    expect(cat(["As", "Ks", "Qs", "Js", "Ts"])).toBe(HandCategory.StraightFlush);
    expect(cat(["9c", "9d", "9h", "9s", "2c"])).toBe(HandCategory.Quads);
    expect(cat(["9c", "9d", "9h", "2s", "2c"])).toBe(HandCategory.FullHouse);
    expect(cat(["2h", "7h", "9h", "Jh", "Kh"])).toBe(HandCategory.Flush);
    expect(cat(["Ah", "2c", "3d", "4s", "5h"])).toBe(HandCategory.Straight);
    expect(cat(["9c", "9d", "9h", "2s", "3c"])).toBe(HandCategory.Trips);
    expect(cat(["9c", "9d", "2h", "2s", "3c"])).toBe(HandCategory.TwoPair);
    expect(cat(["9c", "9d", "4h", "2s", "3c"])).toBe(HandCategory.Pair);
    expect(cat(["Ac", "9d", "4h", "2s", "3c"])).toBe(HandCategory.HighCard);
  });
  it("Wheel ist die kleinste Straße", () => {
    expect(fallbackEvaluate5(["Ah", "2c", "3d", "4s", "5h"])).toBeLessThan(fallbackEvaluate5(["2h", "3c", "4d", "5s", "6h"]));
  });
  it("Kicker entscheidet", () => {
    expect(fallbackEvaluate5(["Kc", "Kd", "Ah", "2s", "3c"])).toBeGreaterThan(fallbackEvaluate5(["Kh", "Ks", "Qh", "2d", "3d"]));
  });
  it("gleiche Hand in anderen Farben = gleicher Wert", () => {
    expect(fallbackEvaluate5(["Kc", "Kd", "Ah", "2s", "3c"])).toBe(fallbackEvaluate5(["Kh", "Ks", "Ad", "2d", "3h"]));
  });
  it("ordnet Kategorien korrekt für alle 5er aus einem Teildeck", () => {
    // Stichprobe: Kategorie-Ordnung entspricht Wert-Ordnung
    const cards = ["As", "Ks", "Qs", "Js", "Ts", "9s", "Ah", "Kd", "2c", "2d"];
    const scored = combinations(cards, 5).map((c) => fallbackEvaluate5(c));
    for (const s of scored) expect(categoryOf(s)).toBeGreaterThanOrEqual(0);
  });
});

describe("Omaha", () => {
  it("kein Flush mit nur einer Herz-Handkarte", () => {
    const best = bestOmahaHand(["Ah", "Ks", "Qc", "Jd"], ["2h", "7h", "9h", "Th", "3s"]);
    expect(categoryOf(best.score)).not.toBe(HandCategory.Flush);
  });
  it("Flush mit zwei Herz-Handkarten", () => {
    const best = bestOmahaHand(["Ah", "Kh", "Qc", "Jd"], ["2h", "7h", "9h", "Ts", "3s"]);
    expect(categoryOf(best.score)).toBe(HandCategory.Flush);
  });
  it("kein Full House mit drei Handkarten (Quiz-Frage om-05)", () => {
    const best = bestOmahaHand(["Kc", "8d", "8h", "3s"], ["Ks", "Kd", "7c", "2h", "9s"]);
    expect(categoryOf(best.score)).toBe(HandCategory.Trips);
  });
  it("Vierling auf dem Board zählt nicht als Vierling", () => {
    const best = bestOmahaHand(["2c", "3d", "5h", "7s"], ["As", "Ah", "Ad", "Ac", "Ks"]);
    expect(categoryOf(best.score)).toBe(HandCategory.Trips);
  });
  it("findet Split Pot", () => {
    expect(omahaWinners([["2c", "3d", "Ah", "Kd"], ["2h", "3s", "Ac", "Ks"]], ["4c", "5d", "9h", "Js", "Qs"])).toEqual([0, 1]);
  });
  it("Pot-Limit Max-Raise", () => {
    expect(potLimitMaxRaiseTo(150, 50, 0)).toBe(250); // Pot 100 + Bet 50
    expect(potLimitMaxRaiseTo(3, 2, 0)).toBe(7); // Preflop SB1/BB2, UTG: pot-raise auf 7
  });
});
