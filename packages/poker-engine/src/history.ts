import type { Card } from "./cards.js";

export type Street = "preflop" | "flop" | "turn" | "river" | "showdown";

export interface HistoryPlayer {
  seat: number;
  playerId: string;
  name: string;
  startStack: number;
  endStack: number;
  /** Vollständige Handkarten. Vor dem Anzeigen mit redactHistory() filtern! */
  holeCards: Card[];
  /** Gewinn/Verlust in dieser Hand (Spielgeld). */
  net: number;
}

export interface ActionRecord {
  street: Street;
  seat: number;
  playerId: string;
  type: "ante" | "smallBlind" | "bigBlind" | "fold" | "check" | "call" | "bet" | "raise" | "allin" | "uncalled";
  /** Chips, die mit dieser Aktion bewegt wurden (bei "uncalled": zurückgegeben). */
  amount: number;
  /** Einsatz des Spielers in dieser Setzrunde nach der Aktion. */
  betTo: number;
}

export interface PotResult {
  index: number;
  amount: number;
  winners: { seat: number; playerId: string; amount: number }[];
}

export interface ShowdownEntry {
  seat: number;
  playerId: string;
  holeCards: Card[];
  handName: string;
  bestCards: Card[];
  score: number;
}

export interface HandHistory {
  handId: string;
  handNumber: number;
  startedAt: string;
  endedAt: string;
  smallBlind: number;
  bigBlind: number;
  ante: number;
  /** Spielvariante (fehlt bei alten Händen = "holdem"). */
  variant?: "holdem" | "omaha" | "omaha5";
  buttonSeat: number;
  players: HistoryPlayer[];
  actions: ActionRecord[];
  board: Card[];
  pots: PotResult[];
  showdown: ShowdownEntry[];
}

/**
 * Handverlauf für einen bestimmten Betrachter: fremde Handkarten werden entfernt,
 * außer sie wurden beim Showdown gezeigt.
 */
export function redactHistory(h: HandHistory, viewerId: string | null): HandHistory {
  const shown = new Set(h.showdown.map((s) => s.playerId));
  return {
    ...h,
    players: h.players.map((p) => ({
      ...p,
      holeCards: p.playerId === viewerId || shown.has(p.playerId) ? p.holeCards.slice() : [],
    })),
  };
}

/** Kurze, lesbare Zusammenfassung (Deutsch) für Listen in der App. */
export function summarizeHistory(h: HandHistory): string {
  const total = h.pots.reduce((s, p) => s + p.amount, 0);
  const names = new Map(h.players.map((p) => [p.playerId, p.name]));
  const winners = [...new Set(h.pots.flatMap((p) => p.winners.map((w) => names.get(w.playerId) ?? w.playerId)))];
  const how = h.showdown.length
    ? ` mit ${h.showdown.find((s) => winners.includes(names.get(s.playerId) ?? ""))?.handName ?? "Showdown"}`
    : "";
  return `Hand #${h.handNumber}: ${winners.join(" & ")} gewinnt ${total}${how}`;
}
