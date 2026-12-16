import { Room, type Client, type AuthContext, type Delayed } from "colyseus";
import { ArraySchema } from "@colyseus/schema";
import {
  PokerError,
  PokerTable,
  computeStats,
  redactHistory,
  summarizeHistory,
  type HandHistory,
  type PlayerAction,
  type GameVariant,
  type TableEvent,
} from "@pokerhome/poker-engine";
import { PlayerState, TableState } from "./state.js";
import { authenticate, authOptionsFromEnv, type AuthOptions, type AuthUser } from "./auth.js";
import { MemoryHandStore, SupabaseHandStore, type HandStore } from "./handStore.js";
import { createVoiceToken, voiceConfigFromEnv, type VoiceConfig } from "./voice.js";

export const VARIANTS: GameVariant[] = ["holdem", "omaha", "omaha5"];

export interface PokerRoomOptions {
  /** holdem (No-Limit, Standard), omaha (PLO, 4 Karten) oder omaha5 (PLO5). */
  variant?: GameVariant;
  /** Gruppe aus Stufe 1. Ist sie gesetzt, dürfen nur Mitglieder an den Tisch. */
  groupId?: string;
  smallBlind?: number;
  bigBlind?: number;
  ante?: number;
  /** Spielgeld pro Platz (kein Echtgeld, keine Verbindung zum Schulden-Zähler). */
  startingStack?: number;
  maxSeats?: number;
  turnSeconds?: number;
  /** Pause zwischen zwei Händen in ms. */
  handPauseMs?: number;
}

/** Abhängigkeiten, in Tests austauschbar. */
export const roomDeps: { auth: AuthOptions; store: HandStore; voice: VoiceConfig | null } = (() => {
  const auth = authOptionsFromEnv();
  return {
    auth,
    store: auth.supabase ? new SupabaseHandStore(auth.supabase) : new MemoryHandStore(),
    voice: voiceConfigFromEnv(),
  };
})();

const RECONNECT_SECONDS = 60;
export const MAX_TIMEOUTS_BEFORE_SITOUT = 2;
const HISTORY_KEEP = 50;

export const int = (v: unknown, def: number, min: number, max: number) => {
  const n = Number(v ?? def);
  return Number.isInteger(n) ? Math.min(max, Math.max(min, n)) : def;
};

export class PokerRoom extends Room<{ state: TableState }> {
  state = new TableState();
  protected table!: PokerTable;
  private turnTimer?: Delayed;
  private nextHandTimer?: Delayed;
  protected handPauseMs = 4000;
  private timeouts = new Map<string, number>();
  protected clientsByPlayer = new Map<string, Client>();
  protected history: HandHistory[] = [];
  /** Stack von Spielern, die den Tisch verlassen haben (kein Gratis-Nachfüllen durch Neu-Beitritt). */
  private leftStacks = new Map<string, number>();

  static async onAuth(token: string, options: any, context: AuthContext): Promise<AuthUser> {
    // Gruppen-ID kommt aus den Raum-Optionen; beim Beitritt schickt die App sie mit.
    return authenticate(roomDeps.auth, token || context.token, options, options?.groupId);
  }

  onCreate(options: PokerRoomOptions = {}) {
    const s = this.state;
    s.groupId = options.groupId ?? "";
    s.variant = VARIANTS.includes(options.variant as GameVariant) ? (options.variant as GameVariant) : "holdem";
    s.maxSeats = int(options.maxSeats, 6, 2, s.variant === "omaha5" ? 8 : 10);
    s.bigBlind = int(options.bigBlind, 10, 2, 1_000_000);
    s.smallBlind = int(options.smallBlind, Math.floor(s.bigBlind / 2), 1, s.bigBlind);
    s.ante = int(options.ante, 0, 0, s.bigBlind);
    s.startingStack = int(options.startingStack, 100 * s.bigBlind, s.bigBlind, 100_000_000);
    s.turnSeconds = int(options.turnSeconds, 30, 5, 300);
    this.handPauseMs = int(options.handPauseMs, 4000, 0, 60_000);
    this.maxClients = s.maxSeats;
    this.setMetadata({ groupId: s.groupId, variant: s.variant, smallBlind: s.smallBlind, bigBlind: s.bigBlind, maxSeats: s.maxSeats });

    this.table = new PokerTable({
      maxSeats: s.maxSeats,
      smallBlind: s.smallBlind,
      bigBlind: s.bigBlind,
      ante: s.ante,
      variant: s.variant as GameVariant,
    });
    this.table.on((e) => this.onTableEvent(e));

    this.onMessage("action", (client, msg: PlayerAction) => this.guard(client, () => {
      this.timeouts.set(this.pid(client), 0);
      this.table.act(this.pid(client), { type: msg?.type, amount: msg?.amount });
    }));
    this.onMessage("sitOut", (client) => this.guard(client, () => this.setSittingOut(this.pid(client), true)));
    this.onMessage("sitIn", (client) => this.guard(client, () => this.setSittingOut(this.pid(client), false)));
    this.onMessage("rebuy", (client) => this.guard(client, () => this.handleRebuy(client)));
    this.onMessage("voiceToken", (client) => {
      this.sendVoiceToken(client).catch((err) => {
        console.error("Sprachchat-Token fehlgeschlagen", err);
        client.send("error", { message: "Sprachchat ist gerade nicht verfügbar" });
      });
    });
    this.onMessage("history", (client, msg: { limit?: number } | undefined) => {
      const limit = int(msg?.limit, 20, 1, HISTORY_KEEP);
      client.send("history", this.history.slice(-limit).reverse().map((h) => redactHistory(h, this.pid(client))));
    });
    this.onMessage("stats", (client) => {
      client.send("stats", [...computeStats(this.history).values()]);
    });
  }

  /** Spielgeld auffüllen (Cash-Tisch). Turniere überschreiben das. */
  protected handleRebuy(client: Client) {
    const s = this.state;
    const seat = this.table.seatOf(this.pid(client));
    if (!seat) throw new PokerError("Du sitzt nicht am Tisch");
    if (seat.stack >= s.startingStack) throw new PokerError("Nachkaufen erst, wenn dein Stack unter dem Start-Stack ist");
    this.table.addChips(seat.playerId, s.startingStack - seat.stack);
    this.syncState();
    this.scheduleNextHand();
  }

  /**
   * Sprachchat: kurzlebiges LiveKit-Token für den Raum dieses Tisches.
   * Nur wer mit dem Tisch verbunden ist (also schon per Supabase und Gruppe geprüft), bekommt eins.
   */
  protected async sendVoiceToken(client: Client) {
    const cfg = roomDeps.voice;
    if (!cfg) {
      client.send("error", { message: "Sprachchat ist auf diesem Server nicht eingerichtet" });
      return;
    }
    const user = client.auth as AuthUser;
    const voiceRoom = `table:${this.roomId}`;
    const token = await createVoiceToken(cfg, { identity: user.userId, name: user.name, room: voiceRoom });
    client.send("voiceToken", { url: cfg.url, token, room: voiceRoom });
  }

  /** Start-Stack für einen neuen Spieler am Tisch. */
  protected stackForNewPlayer(userId: string): number {
    const stack = this.leftStacks.get(userId) || this.state.startingStack;
    this.leftStacks.delete(userId);
    return stack;
  }

  onJoin(client: Client, options: { seat?: number } = {}) {
    const user = client.auth as AuthUser;
    const existing = this.table.seatOf(user.userId);
    if (existing) {
      // Gleicher Spieler, neues Gerät: alte Verbindung ersetzen
      this.clientsByPlayer.get(user.userId)?.leave();
    } else {
      const seat = this.pickSeat(options.seat);
      const stack = this.stackForNewPlayer(user.userId);
      this.table.sitDown(seat, user.userId, user.name, stack);
    }
    this.clientsByPlayer.set(user.userId, client);
    this.syncState();
    this.sendPrivate(user.userId);
    this.scheduleNextHand();
  }

  async onDrop(client: Client) {
    const pid = this.pid(client);
    const p = this.state.players.get(pid);
    if (p) p.connected = false;
    try {
      await this.allowReconnection(client, RECONNECT_SECONDS);
    } catch {
      /* Zeit abgelaufen: onLeave übernimmt */
    }
  }

  onReconnect(client: Client) {
    const pid = this.pid(client);
    this.clientsByPlayer.set(pid, client);
    const p = this.state.players.get(pid);
    if (p) p.connected = true;
    this.sendPrivate(pid);
  }

  onLeave(client: Client) {
    const pid = this.pid(client);
    if (this.clientsByPlayer.get(pid) !== client) return; // durch neues Gerät ersetzt
    this.clientsByPlayer.delete(pid);
    const seat = this.table.seatOf(pid);
    if (seat) {
      this.leftStacks.set(pid, seat.stack);
      this.table.standUp(pid);
    }
    this.syncState();
  }

  onDispose() {
    this.turnTimer?.clear();
    this.nextHandTimer?.clear();
  }

  // ------------------------------------------------------------------ intern

  protected pid(client: Client): string {
    return (client.auth as AuthUser).userId;
  }

  protected guard(client: Client, fn: () => void) {
    try {
      fn();
    } catch (err) {
      const message = err instanceof PokerError ? err.message : "Unerwarteter Fehler";
      if (!(err instanceof PokerError)) console.error(err);
      client.send("error", { message });
    }
  }

  private pickSeat(wanted?: number): number {
    if (wanted !== undefined && Number.isInteger(wanted) && wanted >= 0 && wanted < this.table.maxSeats && !this.table.seats[wanted]) {
      return wanted;
    }
    const free = this.table.seats.findIndex((s) => !s);
    if (free < 0) throw new Error("Tisch ist voll");
    return free;
  }

  protected setSittingOut(pid: string, value: boolean) {
    this.table.setSittingOut(pid, value);
    if (!value) this.timeouts.set(pid, 0);
    this.syncState();
    this.scheduleNextHand();
  }

  /** Darf jetzt eine neue Hand gegeben werden? (Turnier: nicht vor dem Start, nicht in der Pause.) */
  protected canDealNextHand(): boolean {
    return true;
  }

  protected scheduleNextHand() {
    if (this.nextHandTimer?.active || !this.table.canStartHand() || !this.canDealNextHand()) return;
    this.nextHandTimer = this.clock.setTimeout(() => {
      if (this.table.canStartHand() && this.canDealNextHand()) {
        for (const p of this.state.players.values()) p.shownCards = new ArraySchema<string>();
        this.table.startHand();
        this.syncState();
      }
    }, this.handPauseMs);
  }

  protected onTableEvent(e: TableEvent) {
    switch (e.type) {
      case "holeCards":
        this.clientsByPlayer.get(e.playerId)?.send("holeCards", e.cards);
        break;
      case "action": {
        const p = this.state.players.get(e.playerId);
        if (p) p.lastAction = e.amount > 0 ? `${e.action} ${e.betTo}` : e.action;
        this.broadcast("action", e);
        break;
      }
      case "street":
        for (const p of this.state.players.values()) p.lastAction = "";
        break;
      case "turn":
        this.startTurnTimer(e.playerId);
        this.clientsByPlayer.get(e.playerId)?.send("yourTurn", e.legal);
        break;
      case "showdown":
        for (const entry of e.entries) {
          const p = this.state.players.get(entry.playerId);
          if (p) p.shownCards = new ArraySchema<string>(...entry.holeCards);
        }
        this.broadcast("showdown", e.entries);
        break;
      case "potAwarded":
        this.broadcast("potAwarded", e.pot);
        break;
      case "handEnded":
        this.turnTimer?.clear();
        this.onHandEnded(e.history);
        break;
      case "playerBusted":
        this.onPlayerBusted(e.playerId);
        break;
    }
    this.syncState();
  }

  protected onPlayerBusted(playerId: string) {
    this.clientsByPlayer.get(playerId)?.send("busted", { canRebuy: true, amount: this.state.startingStack });
  }

  protected onHandEnded(h: HandHistory) {
    this.history.push(h);
    if (this.history.length > HISTORY_KEEP) this.history.shift();
    this.state.lastHandSummary = summarizeHistory(h);
    for (const [pid, client] of this.clientsByPlayer) client.send("handEnded", redactHistory(h, pid));
    roomDeps.store.save(h, { roomId: this.roomId, groupId: this.state.groupId || null }).catch((err) => {
      console.error("Handverlauf konnte nicht gespeichert werden", err);
    });
    this.scheduleNextHand();
  }

  private startTurnTimer(pid: string) {
    this.turnTimer?.clear();
    const ms = this.state.turnSeconds * 1000;
    this.state.turnDeadline = Date.now() + ms;
    const handNumber = this.table.handNumber;
    this.turnTimer = this.clock.setTimeout(() => {
      const seat = this.table.seatOf(pid);
      if (!seat || this.table.handNumber !== handNumber || this.table.toActSeat !== seat.seat) return;
      const legal = this.table.legalActions(pid);
      if (!legal) return;
      const n = (this.timeouts.get(pid) ?? 0) + 1;
      this.timeouts.set(pid, n);
      if (n >= MAX_TIMEOUTS_BEFORE_SITOUT) this.onRepeatedTimeouts(pid);
      this.table.act(pid, { type: legal.canCheck ? "check" : "fold" });
      this.syncState();
    }, ms);
  }

  /** Spieler hat mehrmals die Zeit überschritten: am Cash-Tisch aussetzen lassen. */
  protected onRepeatedTimeouts(pid: string) {
    this.table.setSittingOut(pid, true);
  }

  /** Spiegelt den Engine-Zustand in den öffentlichen Colyseus-State. */
  protected syncState() {
    const s = this.state;
    const t = this.table;
    s.handNumber = t.handNumber;
    s.street = t.street;
    s.buttonSeat = t.buttonSeat;
    s.toActSeat = t.toActSeat;
    s.currentBet = t.currentBet;
    if (t.toActSeat < 0) s.turnDeadline = 0;
    const blinds = t.currentBlinds;
    s.smallBlind = blinds.smallBlind;
    s.bigBlind = blinds.bigBlind;
    s.ante = blinds.ante;
    if (s.board.length !== t.board.length || t.board.some((c, i) => s.board[i] !== c)) {
      s.board = new ArraySchema<string>(...t.board);
    }

    let pot = 0;
    const seen = new Set<string>();
    for (const seat of t.seats) {
      if (!seat) continue;
      seen.add(seat.playerId);
      let p = s.players.get(seat.playerId);
      if (!p) {
        p = new PlayerState();
        p.playerId = seat.playerId;
        s.players.set(seat.playerId, p);
      }
      p.name = seat.name;
      p.seat = seat.seat;
      p.stack = seat.stack;
      p.bet = t.handInProgress ? seat.bet : 0;
      p.inHand = t.handInProgress && seat.inHand;
      p.folded = seat.folded;
      p.allIn = seat.allIn;
      p.sittingOut = seat.sittingOut;
      p.connected = this.clientsByPlayer.has(seat.playerId) && p.connected;
      if (t.handInProgress) pot += seat.committed;
    }
    for (const id of [...s.players.keys()]) if (!seen.has(id)) s.players.delete(id);
    s.pot = pot;
  }

  /** Nach (Wieder-)Verbindung: eigene Karten und ggf. Zug-Info erneut schicken. */
  protected sendPrivate(pid: string) {
    const client = this.clientsByPlayer.get(pid);
    const seat = this.table.seatOf(pid);
    if (!client || !seat) return;
    if (this.table.handInProgress && seat.inHand) client.send("holeCards", seat.holeCards.slice());
    const legal = this.table.legalActions(pid);
    if (legal) client.send("yourTurn", legal);
  }
}
