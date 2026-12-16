import { Card, fullDeck, Rng, secureRng, shuffle } from "./cards.js";
import { evaluateBest, evaluateOmaha } from "./evaluator.js";
import type {
  ActionRecord,
  HandHistory,
  HistoryPlayer,
  PotResult,
  ShowdownEntry,
  Street,
} from "./history.js";

export interface BlindLevel {
  smallBlind: number;
  bigBlind: number;
  /** Ante pro Spieler und Hand (Standard 0). */
  ante?: number;
}

/** Spielvariante: Texas Hold'em (No-Limit) oder Pot-Limit Omaha mit 4 bzw. 5 Handkarten. */
export type GameVariant = "holdem" | "omaha" | "omaha5";

export const HOLE_CARDS: Record<GameVariant, number> = { holdem: 2, omaha: 4, omaha5: 5 };

export interface TableConfig extends BlindLevel {
  /** Standard: "holdem" (No-Limit). "omaha"/"omaha5" spielen Pot-Limit. */
  variant?: GameVariant;
  /** Anzahl Sitzplätze, 2 bis 10. */
  maxSeats: number;
  /** Zufallsquelle fürs Mischen (Standard: kryptografisch sicher). */
  rng?: Rng;
  /** Erzeugt eindeutige Hand-IDs (Standard: crypto.randomUUID). */
  idFactory?: () => string;
  /** Uhr für Zeitstempel im Handverlauf (Standard: Date.now). */
  now?: () => number;
}

export type ActionType = "fold" | "check" | "call" | "bet" | "raise" | "allin";

export interface PlayerAction {
  type: ActionType;
  /** Bei bet/raise: Gesamteinsatz in dieser Setzrunde ("erhöhen auf"). */
  amount?: number;
}

export interface Seat {
  seat: number;
  playerId: string;
  name: string;
  stack: number;
  /** Einsatz in der aktuellen Setzrunde. */
  bet: number;
  /** Gesamteinsatz in der laufenden Hand. */
  committed: number;
  holeCards: Card[];
  inHand: boolean;
  folded: boolean;
  allIn: boolean;
  /** Hat seit der letzten vollen Erhöhung gehandelt (steuert das Recht zu erhöhen). */
  hasActed: boolean;
  sittingOut: boolean;
  leaveAfterHand: boolean;
}

export interface LegalActions {
  canFold: boolean;
  canCheck: boolean;
  /** Betrag zum Mitgehen (0, wenn Checken möglich). Bereits auf den Stack begrenzt. */
  callAmount: number;
  /** true, wenn bet (noch kein Einsatz) statt raise gilt. */
  isBet: boolean;
  canRaise: boolean;
  /** Kleinster erlaubter Gesamteinsatz für bet/raise (oder All-in, wenn weniger). */
  minRaiseTo: number;
  /** Größter möglicher Gesamteinsatz (= All-in). */
  maxRaiseTo: number;
}

export type TableEvent =
  | { type: "handStarted"; handNumber: number; handId: string; buttonSeat: number }
  | { type: "holeCards"; playerId: string; cards: Card[] }
  | { type: "posted"; seat: number; playerId: string; kind: "ante" | "smallBlind" | "bigBlind"; amount: number }
  | { type: "action"; seat: number; playerId: string; action: ActionType; amount: number; betTo: number; street: Street }
  | { type: "turn"; seat: number; playerId: string; legal: LegalActions }
  | { type: "street"; street: Street; board: Card[] }
  | { type: "showdown"; entries: ShowdownEntry[] }
  | { type: "potAwarded"; pot: PotResult }
  | { type: "handEnded"; history: HandHistory }
  | { type: "playerBusted"; playerId: string; seat: number };

export type TableListener = (event: TableEvent) => void;

export class PokerError extends Error {}

export class PokerTable {
  readonly maxSeats: number;
  readonly variant: GameVariant;
  private blinds: Required<BlindLevel>;
  private pendingBlinds: Required<BlindLevel> | null = null;
  private readonly rng: Rng;
  private readonly idFactory: () => string;
  private readonly now: () => number;
  private listeners: TableListener[] = [];

  seats: (Seat | null)[];
  street: Street | "idle" = "idle";
  board: Card[] = [];
  buttonSeat = -1;
  toActSeat = -1;
  currentBet = 0;
  lastRaiseSize = 0;
  handNumber = 0;
  lastHand: HandHistory | null = null;

  private deck: Card[] = [];
  private history: HandHistory | null = null;

  constructor(config: TableConfig) {
    if (config.maxSeats < 2 || config.maxSeats > 10) throw new PokerError("maxSeats muss zwischen 2 und 10 liegen");
    validateBlinds(config);
    this.maxSeats = config.maxSeats;
    this.variant = config.variant ?? "holdem";
    if (!(this.variant in HOLE_CARDS)) throw new PokerError("Unbekannte Spielvariante");
    if (this.variant === "omaha5" && config.maxSeats > 8) throw new PokerError("PLO5 höchstens 8 Plätze (Kartenanzahl)");
    if (this.variant === "omaha" && config.maxSeats > 10) throw new PokerError("Omaha höchstens 10 Plätze");
    this.blinds = { smallBlind: config.smallBlind, bigBlind: config.bigBlind, ante: config.ante ?? 0 };
    this.rng = config.rng ?? secureRng;
    this.idFactory = config.idFactory ?? (() => globalThis.crypto.randomUUID());
    this.now = config.now ?? Date.now;
    this.seats = Array.from({ length: config.maxSeats }, () => null);
  }

  // ---------------------------------------------------------------- Ereignisse

  on(listener: TableListener): () => void {
    this.listeners.push(listener);
    return () => {
      this.listeners = this.listeners.filter((l) => l !== listener);
    };
  }

  private emit(event: TableEvent) {
    for (const l of this.listeners) l(event);
  }

  // ---------------------------------------------------------------- Sitzplätze

  get handInProgress(): boolean {
    return this.street !== "idle";
  }

  get currentBlinds(): Required<BlindLevel> {
    return { ...this.blinds };
  }

  /** Neue Blinds/Ante, wirksam ab der nächsten Hand (für Turniere/Blind-Timer). */
  setBlinds(level: BlindLevel) {
    validateBlinds(level);
    const next = { smallBlind: level.smallBlind, bigBlind: level.bigBlind, ante: level.ante ?? 0 };
    if (this.handInProgress) this.pendingBlinds = next;
    else this.blinds = next;
  }

  seatOf(playerId: string): Seat | undefined {
    return this.seats.find((s): s is Seat => !!s && s.playerId === playerId);
  }

  sitDown(seat: number, playerId: string, name: string, stack: number): Seat {
    if (seat < 0 || seat >= this.maxSeats) throw new PokerError("Ungültiger Platz");
    if (this.seats[seat]) throw new PokerError("Platz ist besetzt");
    if (this.seatOf(playerId)) throw new PokerError("Spieler sitzt bereits am Tisch");
    assertChips(stack, "Stack");
    const s: Seat = {
      seat,
      playerId,
      name,
      stack,
      bet: 0,
      committed: 0,
      holeCards: [],
      inHand: false,
      folded: false,
      allIn: false,
      hasActed: false,
      sittingOut: false,
      leaveAfterHand: false,
    };
    this.seats[seat] = s;
    return s;
  }

  /** Verlässt den Tisch. Während einer Hand wird gefoldet und nach der Hand entfernt. */
  standUp(playerId: string): void {
    const s = this.requireSeat(playerId);
    if (this.handInProgress && s.inHand && !s.folded) {
      s.leaveAfterHand = true;
      this.foldOutOfTurn(s);
      return;
    }
    if (this.handInProgress && s.inHand) {
      s.leaveAfterHand = true;
      return;
    }
    this.seats[s.seat] = null;
  }

  setSittingOut(playerId: string, sittingOut: boolean) {
    this.requireSeat(playerId).sittingOut = sittingOut;
  }

  /** Spielgeld nachkaufen, nur zwischen Händen. */
  addChips(playerId: string, amount: number) {
    const s = this.requireSeat(playerId);
    if (this.handInProgress && s.inHand) throw new PokerError("Nachkaufen nur zwischen Händen");
    assertChips(amount, "Betrag");
    s.stack += amount;
  }

  private requireSeat(playerId: string): Seat {
    const s = this.seatOf(playerId);
    if (!s) throw new PokerError("Spieler sitzt nicht am Tisch");
    return s;
  }

  // ---------------------------------------------------------------- Hand starten

  /** Spieler, die die nächste Hand mitspielen würden. */
  eligibleSeats(): Seat[] {
    return this.seats.filter((s): s is Seat => !!s && s.stack > 0 && !s.sittingOut && !s.leaveAfterHand);
  }

  canStartHand(): boolean {
    return !this.handInProgress && this.eligibleSeats().length >= 2;
  }

  /** Startet eine Hand. `deck` nur für Tests (vorgegebene Kartenreihenfolge). */
  startHand(deck?: Card[]): void {
    if (this.handInProgress) throw new PokerError("Es läuft bereits eine Hand");
    const players = this.eligibleSeats();
    if (players.length < 2) throw new PokerError("Mindestens 2 Spieler mit Chips nötig");

    this.handNumber++;
    this.deck = deck ? deck.slice() : shuffle(fullDeck(), this.rng);
    this.board = [];
    this.currentBet = 0;
    this.lastRaiseSize = this.blinds.bigBlind;

    for (const s of this.seats) {
      if (!s) continue;
      s.bet = 0;
      s.committed = 0;
      s.holeCards = [];
      s.folded = false;
      s.allIn = false;
      s.hasActed = false;
      s.inHand = players.includes(s);
    }

    this.buttonSeat = this.nextSeat(this.buttonSeat, (s) => s.inHand);
    const headsUp = players.length === 2;
    const sbSeat = headsUp ? this.buttonSeat : this.nextSeat(this.buttonSeat, (s) => s.inHand);
    const bbSeat = this.nextSeat(sbSeat, (s) => s.inHand);

    const handId = this.idFactory();
    this.history = {
      handId,
      handNumber: this.handNumber,
      startedAt: new Date(this.now()).toISOString(),
      endedAt: "",
      smallBlind: this.blinds.smallBlind,
      bigBlind: this.blinds.bigBlind,
      ante: this.blinds.ante,
      variant: this.variant,
      buttonSeat: this.buttonSeat,
      players: players.map<HistoryPlayer>((s) => ({
        seat: s.seat,
        playerId: s.playerId,
        name: s.name,
        startStack: s.stack,
        endStack: s.stack,
        holeCards: [],
        net: 0,
      })),
      actions: [],
      board: [],
      pots: [],
      showdown: [],
    };
    this.street = "preflop";
    this.emit({ type: "handStarted", handNumber: this.handNumber, handId, buttonSeat: this.buttonSeat });

    // Antes
    if (this.blinds.ante > 0) {
      for (const s of this.inHandSeatsFrom(sbSeat)) {
        const amt = Math.min(this.blinds.ante, s.stack);
        s.stack -= amt;
        s.committed += amt;
        if (s.stack === 0) s.allIn = true;
        this.record(s, "ante", amt, 0);
        this.emit({ type: "posted", seat: s.seat, playerId: s.playerId, kind: "ante", amount: amt });
      }
    }
    this.postBlind(this.seats[sbSeat]!, this.blinds.smallBlind, "smallBlind");
    this.postBlind(this.seats[bbSeat]!, this.blinds.bigBlind, "bigBlind");
    this.currentBet = this.blinds.bigBlind;

    // Karten austeilen: eine Runde pro Handkarte, beginnend links vom Button
    const order = this.inHandSeatsFrom(this.nextSeat(this.buttonSeat, (s) => s.inHand));
    for (let round = 0; round < HOLE_CARDS[this.variant]; round++) for (const s of order) s.holeCards.push(this.draw());
    for (const s of order) {
      this.historyPlayer(s).holeCards = s.holeCards.slice();
      this.emit({ type: "holeCards", playerId: s.playerId, cards: s.holeCards.slice() });
    }

    const first = headsUp ? sbSeat : this.nextSeat(bbSeat, (s) => s.inHand);
    this.toActSeat = this.prevSeat(first, (s) => s.inHand); // Startpunkt, advance sucht ab dem nächsten
    this.advance();
  }

  private postBlind(s: Seat, blind: number, kind: "smallBlind" | "bigBlind") {
    const amt = Math.min(blind, s.stack);
    s.stack -= amt;
    s.bet += amt;
    s.committed += amt;
    if (s.stack === 0) s.allIn = true;
    this.record(s, kind, amt, s.bet);
    this.emit({ type: "posted", seat: s.seat, playerId: s.playerId, kind, amount: amt });
  }

  private draw(): Card {
    const c = this.deck.shift();
    if (!c) throw new PokerError("Deck ist leer");
    return c;
  }

  // ---------------------------------------------------------------- Aktionen

  legalActions(playerId: string): LegalActions | null {
    const s = this.seatOf(playerId);
    if (!s || !this.handInProgress || this.toActSeat !== s.seat) return null;
    const toCall = Math.max(0, this.currentBet - s.bet);
    const allInTo = s.bet + s.stack;
    const maxRaiseTo = this.isPotLimit ? Math.min(allInTo, this.potLimitRaiseTo(s)) : allInTo;
    const othersCanRespond = this.activeSeats().some((o) => o !== s && !o.allIn);
    const canRaise = !s.hasActed && maxRaiseTo > this.currentBet && othersCanRespond;
    const minFull = this.currentBet === 0 ? this.blinds.bigBlind : this.currentBet + this.lastRaiseSize;
    return {
      canFold: true,
      canCheck: toCall === 0,
      callAmount: Math.min(toCall, s.stack),
      isBet: this.currentBet === 0,
      canRaise,
      minRaiseTo: Math.min(minFull, maxRaiseTo),
      maxRaiseTo,
    };
  }

  /** Omaha wird Pot-Limit gespielt, Hold'em No-Limit. */
  get isPotLimit(): boolean {
    return this.variant !== "holdem";
  }

  /**
   * Größter erlaubter Gesamteinsatz bei Pot-Limit: erst callen, dann um den ganzen Pot
   * (inkl. dieses Calls) erhöhen. Pot = alle Chips dieser Hand inkl. laufender Einsätze.
   */
  private potLimitRaiseTo(s: Seat): number {
    const toCall = Math.max(0, this.currentBet - s.bet);
    let pot = 0;
    for (const o of this.seats) if (o && o.inHand) pot += o.committed;
    return this.currentBet + pot + toCall;
  }

  act(playerId: string, action: PlayerAction): void {
    const s = this.seatOf(playerId);
    if (!s) throw new PokerError("Spieler sitzt nicht am Tisch");
    const legal = this.legalActions(playerId);
    if (!legal) throw new PokerError("Du bist nicht am Zug");

    const toCall = this.currentBet - s.bet;
    switch (action.type) {
      case "fold":
        s.folded = true;
        this.record(s, "fold", 0, s.bet);
        this.emitAction(s, "fold", 0);
        break;
      case "check":
        if (!legal.canCheck) throw new PokerError("Checken nicht möglich, es liegt ein Einsatz");
        this.record(s, "check", 0, s.bet);
        this.emitAction(s, "check", 0);
        break;
      case "call": {
        if (toCall <= 0) throw new PokerError("Nichts zu callen, bitte checken");
        const amt = this.putIn(s, Math.min(toCall, s.stack));
        this.record(s, "call", amt, s.bet);
        this.emitAction(s, "call", amt);
        break;
      }
      case "bet":
      case "raise":
      case "allin": {
        // Bei Pot-Limit heißt "allin": so viel wie erlaubt (höchstens Pot)
        const target = action.type === "allin" ? (this.isPotLimit ? Math.max(legal.maxRaiseTo, Math.min(s.bet + s.stack, this.currentBet)) : s.bet + s.stack) : action.amount;
        if (target === undefined || !Number.isInteger(target)) throw new PokerError("Betrag fehlt oder ist keine ganze Zahl");
        if (action.type === "bet" && this.currentBet !== 0) throw new PokerError("Es liegt bereits ein Einsatz, bitte raise");
        if (action.type === "raise" && this.currentBet === 0) throw new PokerError("Noch kein Einsatz, bitte bet");
        if (target > s.bet + s.stack) throw new PokerError("Nicht genug Chips");
        if (this.isPotLimit && target > legal.maxRaiseTo && target > this.currentBet) {
          throw new PokerError(`Pot-Limit: höchstens ${legal.maxRaiseTo}`);
        }
        const isAllIn = target === s.bet + s.stack;

        if (target <= this.currentBet) {
          // All-in für höchstens den Call-Betrag
          if (!isAllIn) throw new PokerError(`Mindestens ${legal.minRaiseTo} nötig`);
          const amt = this.putIn(s, target - s.bet);
          this.record(s, "allin", amt, s.bet);
          this.emitAction(s, "allin", amt);
          break;
        }
        if (!legal.canRaise) throw new PokerError("Erhöhen ist hier nicht erlaubt, nur callen oder folden");
        if (target < legal.minRaiseTo && !isAllIn) throw new PokerError(`Mindestens ${legal.minRaiseTo} nötig`);

        const raiseSize = target - this.currentBet;
        const fullRaise = this.currentBet === 0 ? target >= this.blinds.bigBlind : raiseSize >= this.lastRaiseSize;
        const kind: ActionType = isAllIn ? "allin" : this.currentBet === 0 ? "bet" : "raise";
        const amt = this.putIn(s, target - s.bet);
        if (fullRaise) {
          this.lastRaiseSize = Math.max(raiseSize, this.blinds.bigBlind);
          for (const o of this.activeSeats()) if (o !== s) o.hasActed = false;
        }
        this.currentBet = target;
        this.record(s, kind, amt, s.bet);
        this.emitAction(s, kind, amt);
        break;
      }
      default:
        throw new PokerError("Unbekannte Aktion");
    }
    s.hasActed = true;
    this.advance();
  }

  private putIn(s: Seat, amount: number): number {
    s.stack -= amount;
    s.bet += amount;
    s.committed += amount;
    if (s.stack === 0) s.allIn = true;
    return amount;
  }

  /** Fold außerhalb der Reihe (Tisch verlassen, Verbindung weg). */
  private foldOutOfTurn(s: Seat) {
    if (this.toActSeat === s.seat) {
      this.act(s.playerId, { type: "fold" });
      return;
    }
    s.folded = true;
    s.hasActed = true;
    this.record(s, "fold", 0, s.bet);
    this.emitAction(s, "fold", 0);
    if (this.activeSeats().length === 1) this.finishHand();
  }

  // ---------------------------------------------------------------- Ablauf

  /** Spieler, die noch in der Hand sind (nicht gefoldet). */
  private activeSeats(): Seat[] {
    return this.seats.filter((s): s is Seat => !!s && s.inHand && !s.folded);
  }

  private advance(): void {
    const active = this.activeSeats();
    if (active.length === 1) return this.finishHand();

    const canAct = active.filter((s) => !s.allIn);
    const maxBet = Math.max(...active.map((s) => s.bet));
    const roundDone =
      canAct.length === 0 ||
      (canAct.length === 1 && canAct[0].bet >= maxBet) ||
      canAct.every((s) => s.hasActed && s.bet === this.currentBet);

    if (!roundDone) {
      this.toActSeat = this.nextSeat(this.toActSeat, (s) => s.inHand && !s.folded && !s.allIn && (!s.hasActed || s.bet < this.currentBet));
      const s = this.seats[this.toActSeat]!;
      this.emit({ type: "turn", seat: s.seat, playerId: s.playerId, legal: this.legalActions(s.playerId)! });
      return;
    }

    // Setzrunde abschließen
    for (const s of active) {
      s.bet = 0;
      s.hasActed = false;
    }
    this.currentBet = 0;
    this.lastRaiseSize = this.blinds.bigBlind;

    if (this.street === "river") return this.finishHand();

    const runOut = canAct.length <= 1;
    this.dealNextStreet();
    if (runOut) {
      while ((this.street as Street | "idle") !== "river") this.dealNextStreet();
      return this.finishHand();
    }
    this.toActSeat = this.buttonSeat; // erster aktiver Spieler links vom Button
    this.advance();
  }

  private dealNextStreet() {
    this.draw(); // Burn-Karte
    if (this.street === "preflop") {
      this.street = "flop";
      this.board.push(this.draw(), this.draw(), this.draw());
    } else if (this.street === "flop") {
      this.street = "turn";
      this.board.push(this.draw());
    } else if (this.street === "turn") {
      this.street = "river";
      this.board.push(this.draw());
    }
    this.history!.board = this.board.slice();
    this.emit({ type: "street", street: this.street as Street, board: this.board.slice() });
  }

  private finishHand(): void {
    const h = this.history!;
    const active = this.activeSeats();
    const participants = this.seats.filter((s): s is Seat => !!s && s.inHand);

    // Nicht gecallten Einsatz zurückgeben
    const sorted = participants.slice().sort((a, b) => b.committed - a.committed);
    if (sorted.length >= 2 && sorted[0].committed > sorted[1].committed) {
      const refund = sorted[0].committed - sorted[1].committed;
      sorted[0].committed -= refund;
      sorted[0].stack += refund;
      h.actions.push({ street: this.street as Street, seat: sorted[0].seat, playerId: sorted[0].playerId, type: "uncalled", amount: refund, betTo: 0 });
    }

    const showdown = active.length > 1;
    const scores = new Map<Seat, number>();
    if (showdown) {
      this.street = "showdown";
      const entries: ShowdownEntry[] = active.map((s) => {
        const best = this.variant === "holdem" ? evaluateBest([...s.holeCards, ...this.board]) : evaluateOmaha(s.holeCards, this.board);
        scores.set(s, best.score);
        return { seat: s.seat, playerId: s.playerId, holeCards: s.holeCards.slice(), handName: best.name, bestCards: best.cards, score: best.score };
      });
      h.showdown = entries;
      this.emit({ type: "showdown", entries });
    }

    // Pots (Haupt- und Side-Pots)
    const levels = [...new Set(active.map((s) => s.committed))].sort((a, b) => a - b);
    let prev = 0;
    const pots: { amount: number; eligible: Seat[] }[] = [];
    for (const level of levels) {
      let amount = 0;
      for (const p of participants) amount += Math.max(0, Math.min(p.committed, level) - prev);
      if (amount > 0) pots.push({ amount, eligible: active.filter((s) => s.committed >= level) });
      prev = level;
    }
    // Sicherheitsnetz: Reste von gefoldeten Spielern über dem höchsten Level
    const leftover = participants.reduce((sum, p) => sum + Math.max(0, p.committed - prev), 0);
    if (leftover > 0) {
      if (pots.length) pots[pots.length - 1].amount += leftover;
      else pots.push({ amount: leftover, eligible: active });
    }

    pots.forEach((pot, index) => {
      let winners = pot.eligible;
      if (showdown && winners.length > 1) {
        const best = Math.max(...winners.map((s) => scores.get(s)!));
        winners = winners.filter((s) => scores.get(s) === best);
      }
      // Reihenfolge ab links vom Button, für den ungeraden Rest-Chip
      winners = this.orderFromButton(winners);
      const share = Math.floor(pot.amount / winners.length);
      let rest = pot.amount - share * winners.length;
      const result: PotResult = { index, amount: pot.amount, winners: [] };
      for (const w of winners) {
        const won = share + (rest > 0 ? 1 : 0);
        if (rest > 0) rest--;
        w.stack += won;
        result.winners.push({ seat: w.seat, playerId: w.playerId, amount: won });
      }
      h.pots.push(result);
      this.emit({ type: "potAwarded", pot: result });
    });

    for (const p of participants) {
      const hp = this.historyPlayer(p);
      hp.endStack = p.stack;
      hp.net = p.stack - hp.startStack;
    }
    h.board = this.board.slice();
    h.endedAt = new Date(this.now()).toISOString();

    this.lastHand = h;
    this.history = null;
    this.street = "idle";
    this.toActSeat = -1;
    this.currentBet = 0;
    for (const s of participants) {
      s.bet = 0;
      s.inHand = false;
    }
    if (this.pendingBlinds) {
      this.blinds = this.pendingBlinds;
      this.pendingBlinds = null;
    }

    this.emit({ type: "handEnded", history: h });
    for (const p of participants) {
      if (p.stack === 0) this.emit({ type: "playerBusted", playerId: p.playerId, seat: p.seat });
      if (p.leaveAfterHand) this.seats[p.seat] = null;
    }
  }

  // ---------------------------------------------------------------- Hilfen

  private record(s: Seat, type: ActionRecord["type"], amount: number, betTo: number) {
    this.history?.actions.push({ street: this.street as Street, seat: s.seat, playerId: s.playerId, type, amount, betTo });
  }

  private emitAction(s: Seat, action: ActionType, amount: number) {
    this.emit({ type: "action", seat: s.seat, playerId: s.playerId, action, amount, betTo: s.bet, street: this.street as Street });
  }

  private historyPlayer(s: Seat): HistoryPlayer {
    return this.history!.players.find((p) => p.playerId === s.playerId)!;
  }

  private nextSeat(from: number, pred: (s: Seat) => boolean): number {
    for (let i = 1; i <= this.maxSeats; i++) {
      const idx = (((from + i) % this.maxSeats) + this.maxSeats) % this.maxSeats;
      const s = this.seats[idx];
      if (s && pred(s)) return idx;
    }
    throw new PokerError("Kein passender Platz gefunden");
  }

  private prevSeat(from: number, pred: (s: Seat) => boolean): number {
    for (let i = 1; i <= this.maxSeats; i++) {
      const idx = (((from - i) % this.maxSeats) + this.maxSeats) % this.maxSeats;
      const s = this.seats[idx];
      if (s && pred(s)) return idx;
    }
    throw new PokerError("Kein passender Platz gefunden");
  }

  private inHandSeatsFrom(start: number): Seat[] {
    const out: Seat[] = [];
    for (let i = 0; i < this.maxSeats; i++) {
      const s = this.seats[(start + i) % this.maxSeats];
      if (s && s.inHand) out.push(s);
    }
    return out;
  }

  private orderFromButton(list: Seat[]): Seat[] {
    const dist = (s: Seat) => (s.seat - this.buttonSeat - 1 + this.maxSeats) % this.maxSeats;
    return list.slice().sort((a, b) => dist(a) - dist(b));
  }
}

function validateBlinds(b: BlindLevel) {
  assertChips(b.smallBlind, "Small Blind");
  assertChips(b.bigBlind, "Big Blind");
  if (b.smallBlind > b.bigBlind) throw new PokerError("Small Blind darf nicht größer als Big Blind sein");
  if (b.bigBlind <= 0) throw new PokerError("Big Blind muss größer als 0 sein");
  if (b.ante !== undefined && (!Number.isInteger(b.ante) || b.ante < 0)) throw new PokerError("Ungültige Ante");
}

function assertChips(n: number, label: string) {
  if (!Number.isInteger(n) || n < 0) throw new PokerError(`${label} muss eine ganze Zahl ≥ 0 sein`);
}
