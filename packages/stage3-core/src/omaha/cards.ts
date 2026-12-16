/** Karten kommen aus der Engine (Stufe 2), hier nur Hilfen für Stufe 3. */
export { RANKS, SUITS, rankOf, suitOf, fullDeck, type Card } from "@pokerhome/poker-engine";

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
