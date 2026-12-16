import type { HandHistory } from "./history.js";

export interface PlayerStats {
  playerId: string;
  name: string;
  handsPlayed: number;
  handsWon: number;
  /** Freiwillig Geld in den Pot preflop (call/bet/raise, ohne Blinds). */
  vpipHands: number;
  /** Preflop erhöht. */
  pfrHands: number;
  showdownsSeen: number;
  showdownsWon: number;
  /** Summe Gewinn/Verlust in Spielgeld. */
  netChips: number;
  biggestPotWon: number;
  /** Anteile 0..1, für Anzeige mit 100 multiplizieren. */
  vpip: number;
  pfr: number;
  winRate: number;
  showdownWinRate: number;
}

function empty(playerId: string, name: string): PlayerStats {
  return {
    playerId,
    name,
    handsPlayed: 0,
    handsWon: 0,
    vpipHands: 0,
    pfrHands: 0,
    showdownsSeen: 0,
    showdownsWon: 0,
    netChips: 0,
    biggestPotWon: 0,
    vpip: 0,
    pfr: 0,
    winRate: 0,
    showdownWinRate: 0,
  };
}

const ratio = (a: number, b: number) => (b === 0 ? 0 : a / b);

/** Statistik pro Spieler aus beliebig vielen Handverläufen. */
export function computeStats(histories: HandHistory[]): Map<string, PlayerStats> {
  const out = new Map<string, PlayerStats>();
  for (const h of histories) {
    for (const p of h.players) {
      let s = out.get(p.playerId);
      if (!s) out.set(p.playerId, (s = empty(p.playerId, p.name)));
      s.name = p.name;
      s.handsPlayed++;
      s.netChips += p.net;

      const pre = h.actions.filter((a) => a.playerId === p.playerId && a.street === "preflop");
      if (pre.some((a) => a.type === "call" || a.type === "bet" || a.type === "raise" || (a.type === "allin" && a.amount > 0))) s.vpipHands++;
      if (pre.some((a) => a.type === "raise" || a.type === "bet" || (a.type === "allin" && raisedPreflop(h, a)))) s.pfrHands++;

      const won = h.pots.reduce((sum, pot) => sum + (pot.winners.find((w) => w.playerId === p.playerId)?.amount ?? 0), 0);
      if (won > 0) s.handsWon++;
      if (won > s.biggestPotWon) s.biggestPotWon = won;

      if (h.showdown.some((e) => e.playerId === p.playerId)) {
        s.showdownsSeen++;
        if (won > 0) s.showdownsWon++;
      }
    }
  }
  for (const s of out.values()) {
    s.vpip = ratio(s.vpipHands, s.handsPlayed);
    s.pfr = ratio(s.pfrHands, s.handsPlayed);
    s.winRate = ratio(s.handsWon, s.handsPlayed);
    s.showdownWinRate = ratio(s.showdownsWon, s.showdownsSeen);
  }
  return out;
}

/** War ein Preflop-All-in eine Erhöhung (über dem bis dahin höchsten Einsatz)? */
function raisedPreflop(h: HandHistory, action: HandHistory["actions"][number]): boolean {
  let highest = 0;
  for (const a of h.actions) {
    if (a === action) return a.betTo > highest;
    if (a.street === "preflop") highest = Math.max(highest, a.betTo);
  }
  return false;
}

/** Rangliste nach Spielgeld-Bilanz (nur Spaß, kein Echtgeld!). */
export function leaderboard(histories: HandHistory[]): PlayerStats[] {
  return [...computeStats(histories).values()].sort((a, b) => b.netChips - a.netChips || b.handsWon - a.handsWon);
}
