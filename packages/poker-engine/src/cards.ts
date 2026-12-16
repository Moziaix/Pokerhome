/**
 * Karten als Strings: Rang + Farbe, z. B. "As", "Td", "2c".
 * Ränge: 23456789TJQKA, Farben: s (Pik), h (Herz), d (Karo), c (Kreuz).
 */
export type Card = string;

export const RANKS = "23456789TJQKA";
export const SUITS = "shdc";

/** Rangwert 2..14 (Ass = 14). */
export function rankOf(card: Card): number {
  const i = RANKS.indexOf(card[0]);
  if (i < 0 || card.length !== 2 || !SUITS.includes(card[1])) {
    throw new Error(`Ungültige Karte: ${card}`);
  }
  return i + 2;
}

export function suitOf(card: Card): string {
  return card[1];
}

export function fullDeck(): Card[] {
  const deck: Card[] = [];
  for (const s of SUITS) for (const r of RANKS) deck.push(r + s);
  return deck;
}

/** Zufallsquelle: liefert eine Zahl in [0, 1). Für Tests deterministisch ersetzbar. */
export type Rng = () => number;

/** Kryptografisch sichere Zufallsquelle (Node 19+ / Browser). */
export const secureRng: Rng = () => {
  const buf = new Uint32Array(1);
  globalThis.crypto.getRandomValues(buf);
  return buf[0] / 0x1_0000_0000;
};

/** Fisher-Yates-Mischen, gibt ein neues Array zurück. */
export function shuffle<T>(items: readonly T[], rng: Rng = secureRng): T[] {
  const a = items.slice();
  for (let i = a.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [a[i], a[j]] = [a[j], a[i]];
  }
  return a;
}

/** Deterministische Zufallsquelle (mulberry32) für Tests und Replays. */
export function seededRng(seed: number): Rng {
  let t = seed >>> 0;
  return () => {
    t = (t + 0x6d2b79f5) >>> 0;
    let x = t;
    x = Math.imul(x ^ (x >>> 15), x | 1);
    x ^= x + Math.imul(x ^ (x >>> 7), x | 61);
    return ((x ^ (x >>> 14)) >>> 0) / 0x1_0000_0000;
  };
}
