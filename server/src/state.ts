import { ArraySchema, MapSchema, Schema, type } from "@colyseus/schema";

/** Öffentlich sichtbarer Zustand eines Spielers. Handkarten sind NICHT hier (nur privat per Nachricht). */
export class PlayerState extends Schema {
  @type("string") playerId = "";
  @type("string") name = "";
  @type("uint8") seat = 0;
  @type("uint32") stack = 0;
  @type("uint32") bet = 0;
  @type("boolean") inHand = false;
  @type("boolean") folded = false;
  @type("boolean") allIn = false;
  @type("boolean") sittingOut = false;
  @type("boolean") connected = true;
  /** Letzte Aktion als Text, z. B. "raise 40" (für die Anzeige am Platz). */
  @type("string") lastAction = "";
  /** Beim Showdown aufgedeckte Karten, sonst leer. */
  @type(["string"]) shownCards = new ArraySchema<string>();
}

export class TableState extends Schema {
  @type("string") groupId = "";
  /** holdem | omaha | omaha5 */
  @type("string") variant = "holdem";
  @type("uint8") maxSeats = 6;
  @type("uint32") smallBlind = 5;
  @type("uint32") bigBlind = 10;
  @type("uint32") ante = 0;
  @type("uint32") startingStack = 1000;
  @type("uint16") turnSeconds = 30;

  @type("uint32") handNumber = 0;
  /** idle | preflop | flop | turn | river | showdown */
  @type("string") street = "idle";
  @type(["string"]) board = new ArraySchema<string>();
  /** Summe aller Einsätze dieser Hand (inkl. laufender Setzrunde). */
  @type("uint32") pot = 0;
  @type("uint32") currentBet = 0;
  @type("int8") buttonSeat = -1;
  @type("int8") toActSeat = -1;
  /** Unix-Zeit in ms, bis wann der Spieler am Zug handeln muss. */
  @type("float64") turnDeadline = 0;
  /** Kurztext zur letzten Hand, z. B. "Hand #3: Anna gewinnt 120 mit Flush". */
  @type("string") lastHandSummary = "";

  /** Spieler nach playerId. */
  @type({ map: PlayerState }) players = new MapSchema<PlayerState>();
}
