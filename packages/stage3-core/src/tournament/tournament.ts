import { BlindLevel, levelAt } from "./blinds.js";
import { distributePrizePool, payoutPercentages } from "./payouts.js";

/**
 * Turnierzustand (Freezeout mit optionalen Rebuys/Add-on), unabhängig vom Tisch.
 * Der Tisch aus Stufe 2 meldet "playerBusted"; dieser Zustand vergibt Plätze.
 */
export interface TournamentConfig {
  id: string;
  name: string;
  startingStack: number;
  /** Spielgeld-Buy-in (virtuelle Chips des Profils, nie Echtgeld) */
  buyIn: number;
  structure: BlindLevel[];
  maxPerTable: number;
  /** Rebuys erlaubt bis einschließlich dieses Levels (0 = Freezeout) */
  rebuyUntilLevel: number;
  maxRebuysPerPlayer: number;
}

export interface Entry {
  playerId: string;
  rebuys: number;
  /** 1 = Sieger; undefined = noch im Turnier */
  place?: number;
  bustedAtMinute?: number;
}

export type TournamentStatus = "registering" | "running" | "finished";

export class Tournament {
  readonly config: TournamentConfig;
  status: TournamentStatus = "registering";
  entries = new Map<string, Entry>();
  startedAtMs?: number;

  constructor(config: TournamentConfig) {
    this.config = config;
  }

  register(playerId: string): void {
    if (this.status !== "registering") throw new Error("Anmeldung geschlossen");
    if (this.entries.has(playerId)) throw new Error("Bereits angemeldet");
    this.entries.set(playerId, { playerId, rebuys: 0 });
  }

  unregister(playerId: string): void {
    if (this.status !== "registering") throw new Error("Anmeldung geschlossen");
    this.entries.delete(playerId);
  }

  start(nowMs: number): void {
    if (this.entries.size < 2) throw new Error("Mindestens 2 Spieler");
    this.status = "running";
    this.startedAtMs = nowMs;
  }

  elapsedMinutes(nowMs: number): number {
    return this.startedAtMs === undefined ? 0 : (nowMs - this.startedAtMs) / 60000;
  }

  currentLevel(nowMs: number) {
    return levelAt(this.config.structure, this.elapsedMinutes(nowMs));
  }

  remaining(): Entry[] {
    return [...this.entries.values()].filter((e) => e.place === undefined);
  }

  canRebuy(playerId: string, nowMs: number): boolean {
    const e = this.entries.get(playerId);
    if (!e || this.status !== "running") return false;
    return (
      this.currentLevel(nowMs).level.level <= this.config.rebuyUntilLevel &&
      e.rebuys < this.config.maxRebuysPerPlayer
    );
  }

  /**
   * Spieler hat 0 Chips. Gibt "rebuy" zurück, wenn ein Rebuy möglich ist
   * (UI fragt dann nach), sonst wird der Platz vergeben.
   */
  onPlayerBusted(playerId: string, nowMs: number, offerRebuy = true): "rebuy-offered" | "eliminated" {
    const e = this.entries.get(playerId);
    if (!e || e.place !== undefined) throw new Error("Spieler nicht im Turnier");
    if (offerRebuy && this.canRebuy(playerId, nowMs)) return "rebuy-offered";
    e.place = this.remaining().length; // z. B. 5 übrig -> Platz 5
    e.bustedAtMinute = this.elapsedMinutes(nowMs);
    if (this.remaining().length === 1) {
      this.remaining()[0].place = 1;
      this.status = "finished";
    }
    return "eliminated";
  }

  /** Mehrere Spieler scheiden in derselben Hand aus: Wer mehr Chips zu Beginn hatte, platziert besser. */
  onPlayersBustedSameHand(busted: { playerId: string; chipsAtHandStart: number }[], nowMs: number): void {
    const sorted = [...busted].sort((a, b) => a.chipsAtHandStart - b.chipsAtHandStart);
    for (const b of sorted) {
      if (this.status === "finished") break;
      this.onPlayerBusted(b.playerId, nowMs, false);
    }
  }

  rebuy(playerId: string, nowMs: number): number {
    if (!this.canRebuy(playerId, nowMs)) throw new Error("Rebuy nicht möglich");
    this.entries.get(playerId)!.rebuys++;
    return this.config.startingStack;
  }

  prizePool(): number {
    let n = 0;
    for (const e of this.entries.values()) n += 1 + e.rebuys;
    return n * this.config.buyIn;
  }

  /** Ergebnisliste mit Preisen (Spielgeld) – nur nach Turnierende vollständig. */
  results(): { playerId: string; place: number; prize: number }[] {
    const pct = payoutPercentages(this.entries.size);
    const prizes = distributePrizePool(this.prizePool(), pct);
    return [...this.entries.values()]
      .filter((e) => e.place !== undefined)
      .sort((a, b) => a.place! - b.place!)
      .map((e) => ({ playerId: e.playerId, place: e.place!, prize: prizes[e.place! - 1] ?? 0 }));
  }
}
