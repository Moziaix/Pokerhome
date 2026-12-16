import { evaluateOmaha, type Card } from "@pokerhome/poker-engine";

/**
 * Pot-Limit Omaha (PLO): Hand MUSS aus genau 2 Hole Cards und genau 3 Board-Karten bestehen.
 * Die eigentliche Bewertung macht die Engine (evaluateOmaha); hier nur Hilfen für Quiz und Turniere.
 */
export interface OmahaBest {
  score: number;
  hand: Card[];
}

export function bestOmahaHand(hole: Card[], board: Card[]): OmahaBest {
  const b = evaluateOmaha(hole, board);
  return { score: b.score, hand: b.cards };
}

/** Gibt die Indizes der Gewinner zurück (mehrere bei Split Pot). */
export function omahaWinners(holes: Card[][], board: Card[]): number[] {
  const scores = holes.map((h) => bestOmahaHand(h, board).score);
  const max = Math.max(...scores);
  return scores.flatMap((s, i) => (s === max ? [i] : []));
}

/**
 * Pot-Limit: maximaler Gesamteinsatz ("raise to"). Erst callen, dann um den Pot inkl. Call erhöhen.
 * Entspricht der Regel im Engine-Tisch (PokerTable mit variant "omaha").
 * @param pot alle Chips dieser Hand inkl. laufender Einsätze
 */
export function potLimitMaxRaiseTo(pot: number, toCall: number, alreadyIn: number): number {
  return alreadyIn + toCall + (pot + toCall);
}
