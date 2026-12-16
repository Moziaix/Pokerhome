import type { Client, Delayed } from "colyseus";
import { type } from "@colyseus/schema";
import { PokerError, type GameVariant, type HandHistory } from "@pokerhome/poker-engine";
import { tournament as T } from "@pokerhome/stage3-core";
import { int, PokerRoom, roomDeps, VARIANTS, type PokerRoomOptions } from "./PokerRoom.js";
import { TableState } from "./state.js";
import { MemoryTournamentStore, SupabaseTournamentStore, type TournamentStore } from "./tournamentStore.js";
import type { AuthUser } from "./auth.js";

/**
 * Sit & Go für Freundesrunden (ein Tisch, 2–10 Spieler), Spielgeld.
 * Ablauf: Spieler treten bei (= Anmeldung) → Gastgeber startet → Blinds steigen nach Zeit
 * → wer 0 Chips hat, scheidet aus (oder darf in der Rebuy-Phase nachkaufen) → letzter Spieler gewinnt.
 * Regeln (Blind-Struktur, Plätze, Preise) kommen aus @pokerhome/stage3-core.
 */
export interface TournamentRoomOptions extends PokerRoomOptions {
  name?: string;
  /** Gewünschte Dauer in Minuten (bestimmt die Blind-Struktur). */
  targetMinutes?: number;
  speed?: T.TournamentSpeed;
  withAnte?: boolean;
  /** Pause (5 Min.) nach jeweils so vielen Levels, 0 = keine. */
  breakEveryLevels?: number;
  /** Überschreibt die Level-Dauer (Sekunden). Für kurze Runden und Tests. */
  levelSeconds?: number;
  /** Rebuys bis einschließlich dieses Levels (0 = Freezeout). */
  rebuyUntilLevel?: number;
  maxRebuys?: number;
  /** Bedenkzeit für einen Rebuy nach dem Ausscheiden (Sekunden). */
  rebuySeconds?: number;
  /** Spielgeld-Buy-in, nur für die Preis-Anzeige. */
  buyIn?: number;
  /** Saison-Liga (Stufe 3), in die das Ergebnis zählt. */
  leagueSeasonId?: string;
  /** Startet automatisch, sobald so viele Spieler da sind (0 = nur per "start"). */
  autoStartPlayers?: number;
}

export class TournamentState extends TableState {
  @type("string") name = "Turnier";
  /** registering | running | finished */
  @type("string") status = "registering";
  @type("string") hostId = "";
  @type("uint16") level = 0;
  /** Unix-Zeit (ms), wann das aktuelle Level bzw. die Pause endet. */
  @type("float64") levelEndsAt = 0;
  @type("boolean") onBreak = false;
  @type("uint32") nextSmallBlind = 0;
  @type("uint32") nextBigBlind = 0;
  @type("uint32") nextAnte = 0;
  @type("uint16") entrants = 0;
  @type("uint16") playersLeft = 0;
  @type("uint32") prizePool = 0;
  @type("string") leagueSeasonId = "";
}

export const tournamentDeps: { store: TournamentStore } = {
  store: roomDeps.auth.supabase ? new SupabaseTournamentStore(roomDeps.auth.supabase) : new MemoryTournamentStore(),
};

export class TournamentRoom extends PokerRoom {
  state = new TournamentState();
  private opts!: Required<
    Pick<TournamentRoomOptions, "targetMinutes" | "speed" | "withAnte" | "breakEveryLevels" | "rebuyUntilLevel" | "maxRebuys" | "rebuySeconds" | "buyIn" | "autoStartPlayers">
  > & { levelSeconds?: number };
  private tournament: T.Tournament | null = null;
  private ticker?: Delayed;
  private lastLevel = 0;
  private wasOnBreak = false;
  private rebuyOffers = new Map<string, Delayed>();
  private knockouts = new Map<string, number>();
  private names = new Map<string, string>();
  private startedAtIso = "";

  private get ts(): TournamentState {
    return this.state as TournamentState;
  }

  onCreate(options: TournamentRoomOptions = {}) {
    super.onCreate({ ...options, handPauseMs: options.handPauseMs ?? 3000 });
    const s = this.ts;
    s.name = String(options.name ?? "Turnier").slice(0, 40) || "Turnier";
    s.leagueSeasonId = typeof options.leagueSeasonId === "string" ? options.leagueSeasonId : "";
    this.opts = {
      targetMinutes: int(options.targetMinutes, 90, 10, 600),
      speed: (["turbo", "normal", "deep"] as const).includes(options.speed as T.TournamentSpeed) ? options.speed! : "normal",
      withAnte: options.withAnte ?? true,
      breakEveryLevels: int(options.breakEveryLevels, 0, 0, 20),
      levelSeconds: options.levelSeconds !== undefined ? int(options.levelSeconds, 600, 1, 3600) : undefined,
      rebuyUntilLevel: int(options.rebuyUntilLevel, 0, 0, 20),
      maxRebuys: int(options.maxRebuys, 0, 0, 10),
      rebuySeconds: int(options.rebuySeconds, 20, 1, 120),
      buyIn: int(options.buyIn, 0, 0, 1_000_000),
      autoStartPlayers: int(options.autoStartPlayers, 0, 0, s.maxSeats),
    };
    this.setMetadata({ ...this.metadata, tournament: true, name: s.name, status: s.status });

    this.onMessage("start", (client) => this.guard(client, () => {
      if (this.pid(client) !== s.hostId) throw new PokerError("Nur der Gastgeber kann das Turnier starten");
      this.startTournament();
    }));
  }

  // ------------------------------------------------------------ Anmeldung

  onJoin(client: Client, options: { seat?: number } = {}) {
    const user = client.auth as AuthUser;
    if (this.ts.status !== "registering" && !this.table.seatOf(user.userId)) {
      throw new Error("Das Turnier läuft bereits");
    }
    super.onJoin(client, options);
    this.names.set(user.userId, user.name);
    if (!this.ts.hostId) this.ts.hostId = user.userId;
    this.ts.entrants = this.table.seats.filter(Boolean).length;
    if (this.opts.autoStartPlayers >= 2 && this.ts.entrants >= this.opts.autoStartPlayers) this.startTournament();
  }

  onLeave(client: Client) {
    const pid = this.pid(client);
    if (this.ts.status === "registering") {
      super.onLeave(client);
      this.ts.entrants = this.table.seats.filter(Boolean).length;
      if (this.ts.hostId === pid) this.ts.hostId = this.table.seats.find(Boolean)?.playerId ?? "";
      return;
    }
    // Im laufenden Turnier bleibt der Platz: Wer geht, wird automatisch gefoldet und "ausgeblindet".
    if (this.clientsByPlayer.get(pid) !== client) return;
    this.clientsByPlayer.delete(pid);
    const p = this.state.players.get(pid);
    if (p) p.connected = false;
    this.syncState();
  }

  protected stackForNewPlayer(): number {
    return this.state.startingStack;
  }

  private startTournament() {
    const s = this.ts;
    if (s.status !== "registering") throw new PokerError("Turnier ist schon gestartet");
    const players = this.table.seats.filter((x): x is NonNullable<typeof x> => !!x);
    if (players.length < 2) throw new PokerError("Mindestens 2 Spieler nötig");

    let structure = T.generateBlindStructure({
      startingStack: s.startingStack,
      players: players.length,
      targetMinutes: this.opts.targetMinutes,
      speed: this.opts.speed,
      withAnte: this.opts.withAnte,
      breakEveryLevels: this.opts.breakEveryLevels || undefined,
    });
    if (this.opts.levelSeconds) structure = structure.map((l) => ({ ...l, minutes: this.opts.levelSeconds! / 60 }));

    const t = new T.Tournament({
      id: globalThis.crypto.randomUUID(),
      name: s.name,
      startingStack: s.startingStack,
      buyIn: this.opts.buyIn,
      structure,
      maxPerTable: s.maxSeats,
      rebuyUntilLevel: this.opts.rebuyUntilLevel,
      maxRebuysPerPlayer: this.opts.maxRebuys,
    });
    for (const p of players) {
      t.register(p.playerId);
      this.table.setSittingOut(p.playerId, false);
      this.names.set(p.playerId, p.name);
    }
    const now = Date.now();
    t.start(now);
    this.tournament = t;
    this.startedAtIso = new Date(now).toISOString();
    s.status = "running";
    s.entrants = players.length;
    this.lock();
    this.setMetadata({ ...this.metadata, status: "running" });
    this.broadcast("tournamentStarted", { structure, entrants: players.length });
    this.tick();
    this.ticker = this.clock.setInterval(() => this.tick(), 1000);
    this.scheduleNextHand();
  }

  // ------------------------------------------------------------ Blinds & Pausen

  private tick() {
    const t = this.tournament;
    if (!t || t.status !== "running") return;
    const now = Date.now();
    const cur = t.currentLevel(now);
    const s = this.ts;
    const lvl = cur.level;
    if (lvl.level !== this.lastLevel) {
      this.lastLevel = lvl.level;
      this.table.setBlinds({ smallBlind: lvl.smallBlind, bigBlind: lvl.bigBlind, ante: lvl.ante });
      if (lvl.level > 1) this.broadcast("levelUp", { level: lvl.level, smallBlind: lvl.smallBlind, bigBlind: lvl.bigBlind, ante: lvl.ante });
    }
    s.level = lvl.level;
    s.onBreak = cur.onBreak;
    s.levelEndsAt = now + cur.minutesLeft * 60_000;
    const next = t.config.structure.find((l) => l.level === lvl.level + 1);
    s.nextSmallBlind = next?.smallBlind ?? lvl.smallBlind;
    s.nextBigBlind = next?.bigBlind ?? lvl.bigBlind;
    s.nextAnte = next?.ante ?? lvl.ante;
    s.prizePool = t.prizePool();
    s.playersLeft = t.remaining().length;
    if (this.wasOnBreak && !cur.onBreak) this.scheduleNextHand();
    this.wasOnBreak = cur.onBreak;
    this.syncState();
  }

  protected canDealNextHand(): boolean {
    const t = this.tournament;
    if (!t || t.status !== "running") return false;
    return !t.currentLevel(Date.now()).onBreak;
  }

  // ------------------------------------------------------------ Ausscheiden

  /** Wird pro Spieler von der Engine gemeldet; die Turnierlogik läuft gesammelt in onHandEnded. */
  protected onPlayerBusted(): void {}

  /** Im Turnier wird niemand automatisch auf "Pause" gesetzt (sonst bliebe er mit Chips ewig sitzen). */
  protected onRepeatedTimeouts(): void {}

  protected setSittingOut(pid: string, value: boolean) {
    if (this.ts.status === "running" && value) throw new PokerError("Im Turnier kannst du nicht aussetzen");
    super.setSittingOut(pid, value);
  }

  protected onHandEnded(h: HandHistory) {
    super.onHandEnded(h);
    const t = this.tournament;
    if (!t || t.status !== "running") return;
    const now = Date.now();
    const busted = h.players.filter((p) => p.endStack === 0 && t.entries.get(p.playerId)?.place === undefined && !this.rebuyOffers.has(p.playerId));
    if (busted.length === 0) return;

    // Knockout geht an den Spieler mit dem größten Gewinn in dieser Hand
    const hitman = h.players.filter((p) => p.endStack > 0).sort((a, b) => b.net - a.net)[0];
    const eliminated: { playerId: string; chipsAtHandStart: number }[] = [];
    for (const p of busted) {
      if (t.canRebuy(p.playerId, now)) {
        this.offerRebuy(p.playerId);
      } else {
        eliminated.push({ playerId: p.playerId, chipsAtHandStart: p.startStack });
      }
    }
    if (eliminated.length) {
      if (hitman) this.knockouts.set(hitman.playerId, (this.knockouts.get(hitman.playerId) ?? 0) + eliminated.length);
      t.onPlayersBustedSameHand(eliminated, now);
      for (const e of eliminated) this.afterElimination(e.playerId);
    }
    this.afterBustCheck();
  }

  private offerRebuy(pid: string) {
    const seconds = this.opts.rebuySeconds;
    this.clientsByPlayer.get(pid)?.send("rebuyOffer", { seconds, amount: this.state.startingStack });
    this.rebuyOffers.set(
      pid,
      this.clock.setTimeout(() => {
        this.rebuyOffers.delete(pid);
        const t = this.tournament;
        if (!t || t.status !== "running") return;
        t.onPlayerBusted(pid, Date.now(), false);
        this.afterElimination(pid);
        this.afterBustCheck();
      }, seconds * 1000),
    );
  }

  protected handleRebuy(client: Client) {
    const pid = this.pid(client);
    const offer = this.rebuyOffers.get(pid);
    const t = this.tournament;
    if (!offer || !t) throw new PokerError("Gerade kein Rebuy möglich");
    offer.clear();
    this.rebuyOffers.delete(pid);
    const chips = t.rebuy(pid, Date.now());
    this.table.addChips(pid, chips);
    this.ts.prizePool = t.prizePool();
    this.broadcast("rebuy", { playerId: pid, chips });
    this.syncState();
    this.scheduleNextHand();
  }

  private afterElimination(pid: string) {
    const entry = this.tournament!.entries.get(pid)!;
    this.broadcast("eliminated", { playerId: pid, name: this.names.get(pid) ?? "", place: entry.place });
    const seat = this.table.seatOf(pid);
    if (seat && !this.table.handInProgress) this.table.standUp(pid);
    this.syncState();
  }

  private afterBustCheck() {
    const t = this.tournament!;
    this.ts.playersLeft = t.remaining().length;
    if (t.status === "finished") this.finish();
  }

  // ------------------------------------------------------------ Ende

  private finish() {
    const t = this.tournament!;
    const s = this.ts;
    s.status = "finished";
    this.ticker?.clear();
    for (const o of this.rebuyOffers.values()) o.clear();
    this.rebuyOffers.clear();
    this.setMetadata({ ...this.metadata, status: "finished" });
    const results = t.results().map((r) => ({
      ...r,
      name: this.names.get(r.playerId) ?? "",
      rebuys: t.entries.get(r.playerId)!.rebuys,
      knockouts: this.knockouts.get(r.playerId) ?? 0,
    }));
    this.broadcast("tournamentFinished", { name: s.name, prizePool: t.prizePool(), results });
    this.syncState();
    tournamentDeps.store
      .save({
        id: t.config.id,
        roomId: this.roomId,
        groupId: s.groupId || null,
        leagueSeasonId: s.leagueSeasonId || null,
        name: s.name,
        variant: s.variant as GameVariant,
        startingStack: s.startingStack,
        buyIn: t.config.buyIn,
        prizePool: t.prizePool(),
        startedAt: this.startedAtIso,
        finishedAt: new Date().toISOString(),
        structure: t.config.structure,
        results,
      })
      .catch((err) => console.error("Turnierergebnis konnte nicht gespeichert werden", err));
  }

  onDispose() {
    super.onDispose();
    this.ticker?.clear();
    for (const o of this.rebuyOffers.values()) o.clear();
  }
}

export { VARIANTS };
