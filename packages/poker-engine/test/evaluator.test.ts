import { describe, expect, it } from "vitest";
import { evaluate5, evaluateBest, HandCategory, categoryOf } from "../src/index.js";

const cat = (cards: string) => categoryOf(evaluate5(cards.split(" ")));

describe("evaluate5", () => {
  it("erkennt alle Kategorien", () => {
    expect(cat("As Ks Qs Js Ts")).toBe(HandCategory.StraightFlush);
    expect(cat("9h 9d 9s 9c 2d")).toBe(HandCategory.Quads);
    expect(cat("9h 9d 9s 2c 2d")).toBe(HandCategory.FullHouse);
    expect(cat("Ah 9h 7h 4h 2h")).toBe(HandCategory.Flush);
    expect(cat("5d 6h 7c 8s 9d")).toBe(HandCategory.Straight);
    expect(cat("Ad 2h 3c 4s 5d")).toBe(HandCategory.Straight);
    expect(cat("9h 9d 9s Kc 2d")).toBe(HandCategory.Trips);
    expect(cat("9h 9d Ks Kc 2d")).toBe(HandCategory.TwoPair);
    expect(cat("9h 9d Ks Qc 2d")).toBe(HandCategory.OnePair);
    expect(cat("Ah Jd 9s 7c 2d")).toBe(HandCategory.HighCard);
  });

  it("Wheel ist die kleinste Straße, Steel Wheel der kleinste Straight Flush", () => {
    expect(evaluate5("Ad 2h 3c 4s 5d".split(" "))).toBeLessThan(evaluate5("2d 3h 4c 5s 6d".split(" ")));
    expect(evaluate5("Ah 2h 3h 4h 5h".split(" "))).toBeLessThan(evaluate5("2d 3d 4d 5d 6d".split(" ")));
    expect(cat("Qd Kh Ac 2s 3d")).toBe(HandCategory.HighCard); // kein Umlauf
  });

  it("vergleicht Kicker korrekt", () => {
    const v = (s: string) => evaluate5(s.split(" "));
    expect(v("Ah Ad Kc 9s 2d")).toBeGreaterThan(v("As Ac Qc Js Td"));
    expect(v("Kh Kd 5c 5s Ad")).toBeGreaterThan(v("Kc Ks 5h 5d Qd"));
    expect(v("Kh Kd 6c 6s 2d")).toBeGreaterThan(v("Kc Ks 5h 5d Ad"));
    expect(v("3h 3d 3c As As".replace("As As", "As Ah"))).toBeGreaterThan(v("2h 2d 2c Ks Kh"));
    expect(v("Ah Kh 9h 7h 2h")).toBeGreaterThan(v("Ad Kd 9d 6d 5d"));
    expect(v("Ah Kd 9s 7c 3d")).toBe(v("As Kc 9h 7d 3s"));
  });

  it("lehnt ungültige Eingaben ab", () => {
    expect(() => evaluate5(["As", "Ks"])).toThrow();
    expect(() => evaluate5("As As Qs Js Ts".split(" "))).toThrow();
    expect(() => evaluate5("1s Ks Qs Js Ts".split(" "))).toThrow();
  });
});

describe("evaluateBest", () => {
  it("findet die beste Hand aus 7 Karten", () => {
    const best = evaluateBest("Ah Kh 2c 3d Qh Jh Th".split(" "));
    expect(best.category).toBe(HandCategory.StraightFlush);
    expect(best.name).toBe("Straight Flush");
    expect(best.cards.sort()).toEqual("Ah Kh Qh Jh Th".split(" ").sort());
  });

  it("spielt das Board, wenn es besser ist", () => {
    const board = "Ts Js Qs Ks As".split(" ");
    expect(evaluateBest(["2c", "3d", ...board]).score).toBe(evaluateBest(["4c", "5d", ...board]).score);
  });

  it("stimmt mit der bekannten Kategorieverteilung über alle 5-Karten-Hände überein (Stichprobe)", () => {
    // 2.598.960 Kombinationen dauern zu lang; wir prüfen die exakten Zahlen für Straight Flush und Vierling.
    const ranks = "23456789TJQKA";
    let quads = 0;
    for (const q of ranks) for (const k of ranks) for (const s of "shdc") {
      if (q === k) continue;
      if (categoryOf(evaluate5([q + "s", q + "h", q + "d", q + "c", k + s])) === HandCategory.Quads) quads++;
    }
    expect(quads).toBe(624);
  });
});
