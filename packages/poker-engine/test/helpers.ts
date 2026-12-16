import { fullDeck, PokerTable, TableEvent } from "../src/index.js";

/**
 * Baut ein Deck in Ausgabereihenfolge.
 * hole: Handkarten je Spieler in Ausgabereihenfolge (ab links vom Button).
 * board: 5 Boardkarten. Burn-Karten werden mit unbenutzten Karten aufgefüllt.
 */
export function stackDeck(hole: string[][], board: string[]): string[] {
  const used = new Set([...hole.flat(), ...board]);
  const spare = fullDeck().filter((c) => !used.has(c));
  const deck: string[] = [];
  for (let r = 0; r < 2; r++) for (const h of hole) deck.push(h[r]);
  deck.push(spare.pop()!, board[0], board[1], board[2]);
  deck.push(spare.pop()!, board[3]);
  deck.push(spare.pop()!, board[4]);
  return [...deck, ...spare];
}

export function makeTable(stacks: number[], opts: { sb?: number; bb?: number; ante?: number } = {}) {
  let n = 0;
  const table = new PokerTable({
    maxSeats: Math.max(stacks.length, 2),
    smallBlind: opts.sb ?? 5,
    bigBlind: opts.bb ?? 10,
    ante: opts.ante,
    idFactory: () => `hand-${++n}`,
    now: () => 0,
  });
  const events: TableEvent[] = [];
  table.on((e) => events.push(e));
  stacks.forEach((s, i) => table.sitDown(i, `p${i}`, `Spieler ${i}`, s));
  return { table, events };
}

export const totalChips = (t: PokerTable) =>
  t.seats.reduce((sum, s) => sum + (s ? s.stack + (t.handInProgress ? s.committed : 0) : 0), 0);

export const toAct = (t: PokerTable) => t.seats[t.toActSeat]!.playerId;
