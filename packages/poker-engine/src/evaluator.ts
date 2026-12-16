import { Card, rankOf, suitOf } from "./cards.js";

export enum HandCategory {
  HighCard = 0,
  OnePair = 1,
  TwoPair = 2,
  Trips = 3,
  Straight = 4,
  Flush = 5,
  FullHouse = 6,
  Quads = 7,
  StraightFlush = 8,
}

export const CATEGORY_NAMES_DE: Record<HandCategory, string> = {
  [HandCategory.HighCard]: "Höchste Karte",
  [HandCategory.OnePair]: "Ein Paar",
  [HandCategory.TwoPair]: "Zwei Paare",
  [HandCategory.Trips]: "Drilling",
  [HandCategory.Straight]: "Straße",
  [HandCategory.Flush]: "Flush",
  [HandCategory.FullHouse]: "Full House",
  [HandCategory.Quads]: "Vierling",
  [HandCategory.StraightFlush]: "Straight Flush",
};

const BASE = 15;
const CATEGORY_FACTOR = BASE ** 5;

/** Kategorie aus einem evaluate5-Wert. */
export function categoryOf(score: number): HandCategory {
  return Math.floor(score / CATEGORY_FACTOR) as HandCategory;
}

function encode(category: HandCategory, tiebreak: number[]): number {
  let v = 0;
  for (let i = 0; i < 5; i++) v = v * BASE + (tiebreak[i] ?? 0);
  return category * CATEGORY_FACTOR + v;
}

/**
 * Bewertet genau 5 Karten. Höherer Wert = bessere Hand, gleicher Wert = gleich stark.
 */
export function evaluate5(cards: Card[]): number {
  if (cards.length !== 5) throw new Error("evaluate5 erwartet genau 5 Karten");
  if (new Set(cards).size !== 5) throw new Error("Doppelte Karte");
  const ranks = cards.map(rankOf).sort((a, b) => b - a);
  const flush = cards.every((c) => suitOf(c) === suitOf(cards[0]));

  // Straße (inkl. Wheel A-2-3-4-5)
  const unique = [...new Set(ranks)];
  let straightHigh = 0;
  if (unique.length === 5) {
    if (unique[0] - unique[4] === 4) straightHigh = unique[0];
    else if (unique[0] === 14 && unique[1] === 5 && unique[4] === 2) straightHigh = 5;
  }

  // Gruppen nach (Anzahl desc, Rang desc)
  const counts = new Map<number, number>();
  for (const r of ranks) counts.set(r, (counts.get(r) ?? 0) + 1);
  const groups = [...counts.entries()].sort((a, b) => b[1] - a[1] || b[0] - a[0]);
  const byGroup = groups.map((g) => g[0]);
  const shape = groups.map((g) => g[1]).join("");

  if (straightHigh && flush) return encode(HandCategory.StraightFlush, [straightHigh]);
  if (shape === "41") return encode(HandCategory.Quads, byGroup);
  if (shape === "32") return encode(HandCategory.FullHouse, byGroup);
  if (flush) return encode(HandCategory.Flush, ranks);
  if (straightHigh) return encode(HandCategory.Straight, [straightHigh]);
  if (shape === "311") return encode(HandCategory.Trips, byGroup);
  if (shape === "221") return encode(HandCategory.TwoPair, byGroup);
  if (shape === "2111") return encode(HandCategory.OnePair, byGroup);
  return encode(HandCategory.HighCard, ranks);
}

export interface BestHand {
  score: number;
  category: HandCategory;
  name: string;
  cards: Card[];
}

/** Beste 5-Karten-Hand aus 5 bis 7 Karten (Hold'em: 2 Hand + bis zu 5 Board). */
export function evaluateBest(cards: Card[]): BestHand {
  if (cards.length < 5 || cards.length > 7) throw new Error("evaluateBest erwartet 5 bis 7 Karten");
  let best: BestHand | null = null;
  const n = cards.length;
  for (let a = 0; a < n; a++)
    for (let b = a + 1; b < n; b++)
      for (let c = b + 1; c < n; c++)
        for (let d = c + 1; d < n; d++)
          for (let e = d + 1; e < n; e++) {
            const five = [cards[a], cards[b], cards[c], cards[d], cards[e]];
            const score = evaluate5(five);
            if (!best || score > best.score) {
              const category = categoryOf(score);
              best = { score, category, name: CATEGORY_NAMES_DE[category], cards: five };
            }
          }
  return best!;
}

/**
 * Beste Omaha-Hand: genau 2 Handkarten + genau 3 Boardkarten.
 * Funktioniert für PLO (4 Handkarten) und PLO5 (5 Handkarten).
 */
export function evaluateOmaha(hole: Card[], board: Card[]): BestHand {
  if (hole.length < 4 || hole.length > 6) throw new Error("Omaha braucht 4 bis 6 Handkarten");
  if (board.length < 3 || board.length > 5) throw new Error("Omaha braucht 3 bis 5 Boardkarten");
  let best: BestHand | null = null;
  for (let a = 0; a < hole.length; a++)
    for (let b = a + 1; b < hole.length; b++)
      for (let c = 0; c < board.length; c++)
        for (let d = c + 1; d < board.length; d++)
          for (let e = d + 1; e < board.length; e++) {
            const five = [hole[a], hole[b], board[c], board[d], board[e]];
            const score = evaluate5(five);
            if (!best || score > best.score) {
              const category = categoryOf(score);
              best = { score, category, name: CATEGORY_NAMES_DE[category], cards: five };
            }
          }
  return best!;
}
