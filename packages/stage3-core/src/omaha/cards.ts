/**
 * Kartenformat (mit Stufe 2 abzustimmen): Rang + Farbe, z. B. "As", "Td", "2c".
 * Ränge: 23456789TJQKA, Farben: s h d c.
 */
export type Card = string;

export const RANKS = "23456789TJQKA";
export const SUITS = "shdc";

export function rankOf(card: Card): number {
  const r = RANKS.indexOf(card[0]);
  if (r < 0 || card.length !== 2 || !SUITS.includes(card[1])) {
    throw new Error(`Ungültige Karte: ${card}`);
  }
  return r + 2; // 2..14
}

export function suitOf(card: Card): string {
  return card[1];
}

export function fullDeck(): Card[] {
  const deck: Card[] = [];
  for (const r of RANKS) for (const s of SUITS) deck.push(r + s);
  return deck;
}

/** Alle k-Kombinationen aus einer Liste. */
export function combinations<T>(items: readonly T[], k: number): T[][] {
  const out: T[][] = [];
  const pick: T[] = [];
  const rec = (start: number) => {
    if (pick.length === k) {
      out.push([...pick]);
      return;
    }
    for (let i = start; i <= items.length - (k - pick.length); i++) {
      pick.push(items[i]);
      rec(i + 1);
      pick.pop();
    }
  };
  rec(0);
  return out;
}
