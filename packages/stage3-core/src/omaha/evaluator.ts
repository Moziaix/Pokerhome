import { Card, rankOf, suitOf } from "./cards.js";

/**
 * Schnittstelle zum 5-Karten-Bewerter. Höherer Wert = bessere Hand.
 * Die Hold'em-Engine aus Stufe 2 soll ihren Bewerter hier einstecken
 * (setFiveCardEvaluator), damit es nur EINE Bewertungslogik gibt.
 */
export type FiveCardEvaluator = (cards: Card[]) => number;

export enum HandCategory {
  HighCard = 0,
  Pair = 1,
  TwoPair = 2,
  Trips = 3,
  Straight = 4,
  Flush = 5,
  FullHouse = 6,
  Quads = 7,
  StraightFlush = 8,
}

/**
 * Eigener Ersatz-Bewerter, bis der aus Stufe 2 da ist.
 * Kodierung: Kategorie * 15^5 + Tiebreaker-Ränge (Basis 15).
 */
export const fallbackEvaluate5: FiveCardEvaluator = (cards) => {
  if (cards.length !== 5) throw new Error("Genau 5 Karten nötig");
  const ranks = cards.map(rankOf).sort((a, b) => b - a);
  const flush = cards.every((c) => suitOf(c) === suitOf(cards[0]));

  const counts = new Map<number, number>();
  for (const r of ranks) counts.set(r, (counts.get(r) ?? 0) + 1);
  // nach Häufigkeit, dann Rang absteigend
  const groups = [...counts.entries()].sort((a, b) => b[1] - a[1] || b[0] - a[0]);

  let straightHigh = 0;
  if (counts.size === 5) {
    if (ranks[0] - ranks[4] === 4) straightHigh = ranks[0];
    else if (ranks[0] === 14 && ranks[1] === 5) straightHigh = 5; // A-2-3-4-5
  }

  const encode = (cat: HandCategory, tb: number[]) => {
    let v = cat;
    for (let i = 0; i < 5; i++) v = v * 15 + (tb[i] ?? 0);
    return v;
  };

  if (straightHigh && flush) return encode(HandCategory.StraightFlush, [straightHigh]);
  if (groups[0][1] === 4) return encode(HandCategory.Quads, [groups[0][0], groups[1][0]]);
  if (groups[0][1] === 3 && groups[1][1] === 2)
    return encode(HandCategory.FullHouse, [groups[0][0], groups[1][0]]);
  if (flush) return encode(HandCategory.Flush, ranks);
  if (straightHigh) return encode(HandCategory.Straight, [straightHigh]);
  if (groups[0][1] === 3)
    return encode(HandCategory.Trips, groups.map((g) => g[0]));
  if (groups[0][1] === 2 && groups[1][1] === 2)
    return encode(HandCategory.TwoPair, groups.map((g) => g[0]));
  if (groups[0][1] === 2) return encode(HandCategory.Pair, groups.map((g) => g[0]));
  return encode(HandCategory.HighCard, ranks);
};

export function categoryOf(score: number): HandCategory {
  return Math.floor(score / 15 ** 5) as HandCategory;
}

let current: FiveCardEvaluator = fallbackEvaluate5;

export function setFiveCardEvaluator(fn: FiveCardEvaluator): void {
  current = fn;
}

export function evaluate5(cards: Card[]): number {
  return current(cards);
}
