import { Card, combinations } from "./cards.js";
import { evaluate5 } from "./evaluator.js";

/**
 * Pot-Limit Omaha (PLO): 4 Hole Cards, Hand MUSS aus genau 2 Hole Cards
 * und genau 3 Board-Karten bestehen. 4-Karten- und 5-Karten-Varianten (PLO5)
 * werden über holeCount unterstützt.
 */
export interface OmahaBest {
  score: number;
  hand: Card[];
}

export function bestOmahaHand(hole: Card[], board: Card[]): OmahaBest {
  if (hole.length < 4 || hole.length > 6) throw new Error("Omaha braucht 4–6 Hole Cards");
  if (board.length < 3 || board.length > 5) throw new Error("Board braucht 3–5 Karten");
  let best: OmahaBest = { score: -1, hand: [] };
  for (const h of combinations(hole, 2)) {
    for (const b of combinations(board, 3)) {
      const hand = [...h, ...b];
      const score = evaluate5(hand);
      if (score > best.score) best = { score, hand };
    }
  }
  return best;
}

/** Gibt die Indizes der Gewinner zurück (mehrere bei Split Pot). */
export function omahaWinners(holes: Card[][], board: Card[]): number[] {
  const scores = holes.map((h) => bestOmahaHand(h, board).score);
  const max = Math.max(...scores);
  return scores.flatMap((s, i) => (s === max ? [i] : []));
}

/**
 * Pot-Limit: maximaler Raise-Betrag ("Raise to").
 * Pot-Size-Raise = Call mitzählen, dann Pot inkl. Call als Raise.
 * @param pot Summe aller bereits im Pot liegenden Chips inkl. aller Einsätze der aktuellen Runde
 * @param toCall was der Spieler noch callen muss
 * @param alreadyIn was der Spieler in dieser Setzrunde schon gesetzt hat
 * @returns maximaler Gesamteinsatz des Spielers in dieser Runde ("raise to")
 */
export function potLimitMaxRaiseTo(pot: number, toCall: number, alreadyIn: number): number {
  return alreadyIn + toCall + (pot + toCall);
}
