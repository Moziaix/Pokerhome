import { describe, expect, it } from "vitest";
import { PokerError } from "../src/index.js";
import { makeTable, stackDeck, toAct, totalChips } from "./helpers.js";

describe("Blinds und Reihenfolge", () => {
  it("Heads-up: Button zahlt Small Blind und handelt preflop zuerst, postflop zuletzt", () => {
    const { table } = makeTable([1000, 1000]);
    table.startHand();
    expect(table.buttonSeat).toBe(0);
    expect(table.seats[0]!.bet).toBe(5);
    expect(table.seats[1]!.bet).toBe(10);
    expect(toAct(table)).toBe("p0");
    table.act("p0", { type: "call" });
    expect(toAct(table)).toBe("p1"); // Option für Big Blind
    table.act("p1", { type: "check" });
    expect(table.street).toBe("flop");
    expect(table.board).toHaveLength(3);
    expect(toAct(table)).toBe("p1");
  });

  it("3 Spieler: UTG handelt zuerst, Big Blind bekommt die Option", () => {
    const { table } = makeTable([1000, 1000, 1000]);
    table.startHand();
    // Button 0, SB 1, BB 2
    expect(table.seats[1]!.bet).toBe(5);
    expect(table.seats[2]!.bet).toBe(10);
    expect(toAct(table)).toBe("p0");
    table.act("p0", { type: "call" });
    table.act("p1", { type: "call" });
    expect(toAct(table)).toBe("p2");
    expect(table.legalActions("p2")!.canCheck).toBe(true);
    table.act("p2", { type: "check" });
    expect(table.street).toBe("flop");
    expect(toAct(table)).toBe("p1"); // erster links vom Button
  });

  it("Button wandert weiter", () => {
    const { table } = makeTable([1000, 1000, 1000]);
    table.startHand();
    table.act("p0", { type: "fold" });
    table.act("p1", { type: "fold" });
    expect(table.handInProgress).toBe(false);
    table.startHand();
    expect(table.buttonSeat).toBe(1);
  });

  it("Antes werden von allen gezahlt", () => {
    const { table } = makeTable([1000, 1000, 1000], { ante: 2 });
    table.startHand();
    expect(table.seats.map((s) => s!.committed)).toEqual([2, 7, 12]);
  });

  it("setBlinds wirkt erst ab der nächsten Hand", () => {
    const { table } = makeTable([1000, 1000]);
    table.startHand();
    table.setBlinds({ smallBlind: 10, bigBlind: 20 });
    expect(table.currentBlinds.bigBlind).toBe(10);
    table.act("p0", { type: "fold" });
    expect(table.currentBlinds.bigBlind).toBe(20);
    table.startHand();
    expect(table.seats[0]!.bet + table.seats[1]!.bet).toBe(30);
  });
});

describe("Aktionen und Regeln", () => {
  it("lehnt Aktionen außerhalb der Reihe ab", () => {
    const { table } = makeTable([1000, 1000, 1000]);
    table.startHand();
    expect(() => table.act("p1", { type: "call" })).toThrow(PokerError);
  });

  it("Check ist bei offenem Einsatz verboten", () => {
    const { table } = makeTable([1000, 1000, 1000]);
    table.startHand();
    expect(() => table.act("p0", { type: "check" })).toThrow(/Checken/);
  });

  it("Mindest-Raise: auf mindestens doppelten Einsatz, danach um die letzte Erhöhung", () => {
    const { table } = makeTable([1000, 1000, 1000]);
    table.startHand();
    expect(table.legalActions("p0")!.minRaiseTo).toBe(20);
    expect(() => table.act("p0", { type: "raise", amount: 15 })).toThrow(/Mindestens 20/);
    table.act("p0", { type: "raise", amount: 50 });
    expect(table.legalActions("p1")!.minRaiseTo).toBe(90);
  });

  it("Bet auf dem Flop mindestens Big Blind", () => {
    const { table } = makeTable([1000, 1000]);
    table.startHand();
    table.act("p0", { type: "call" });
    table.act("p1", { type: "check" });
    expect(() => table.act("p1", { type: "bet", amount: 5 })).toThrow();
    table.act("p1", { type: "bet", amount: 10 });
    expect(table.legalActions("p0")!.minRaiseTo).toBe(20);
  });

  it("unvollständige All-in-Erhöhung öffnet die Action nicht wieder", () => {
    const { table } = makeTable([1000, 1000, 130], { sb: 5, bb: 10 });
    table.startHand();
    // Button p0, SB p1, BB p2 (130)
    table.act("p0", { type: "raise", amount: 100 }); // Erhöhung um 90
    table.act("p1", { type: "call" });
    table.act("p2", { type: "allin" }); // auf 130 = nur +30 (< 90)
    const legal = table.legalActions("p0")!;
    expect(legal.callAmount).toBe(30);
    expect(legal.canRaise).toBe(false);
    expect(() => table.act("p0", { type: "raise", amount: 300 })).toThrow(/nicht erlaubt/);
    table.act("p0", { type: "call" });
    table.act("p1", { type: "call" });
    expect(table.street).toBe("flop");
  });

  it("alle folden: letzter Spieler gewinnt, nicht gecallter Einsatz zurück", () => {
    const { table, events } = makeTable([1000, 1000, 1000]);
    table.startHand();
    table.act("p0", { type: "raise", amount: 40 });
    table.act("p1", { type: "fold" });
    table.act("p2", { type: "fold" });
    expect(table.seats.map((s) => s!.stack)).toEqual([1015, 995, 990]);
    const ended = events.find((e) => e.type === "handEnded");
    expect(ended && ended.type === "handEnded" && ended.history.showdown).toEqual([]);
  });
});

describe("Showdown und Pots", () => {
  it("bessere Hand gewinnt den Pot", () => {
    const { table } = makeTable([1000, 1000]);
    // Ausgabe ab links vom Button: p1, dann p0
    table.startHand(stackDeck([["Ah", "Ad"], ["Kc", "Kd"]], ["2s", "7h", "9c", "Jd", "3s"]));
    table.act("p0", { type: "call" });
    table.act("p1", { type: "check" });
    for (let i = 0; i < 3; i++) {
      table.act("p1", { type: "check" });
      table.act("p0", { type: "check" });
    }
    expect(table.seats[1]!.stack).toBe(1010);
    expect(table.seats[0]!.stack).toBe(990);
    expect(table.lastHand!.showdown.find((s) => s.playerId === "p1")!.handName).toBe("Ein Paar");
  });

  it("Split-Pot mit ungeradem Chip an den ersten Gewinner links vom Button", () => {
    const { table } = makeTable([1000, 1000, 1000], { sb: 5, bb: 10 });
    // Button p0, SB p1, BB p2; Ausgabe p1, p2, p0. Board ist eine Straße, p0 und p2 spielen das Board.
    table.startHand(stackDeck([["2c", "3d"], ["2d", "3c"], ["4h", "4d"]], ["Ts", "Js", "Qd", "Kc", "Ah"]));
    table.act("p0", { type: "call" });
    table.act("p1", { type: "fold" });
    table.act("p2", { type: "check" });
    for (let i = 0; i < 3; i++) {
      table.act("p2", { type: "check" });
      table.act("p0", { type: "check" });
    }
    // Pot 25: p2 sitzt näher links vom Button und bekommt den Rest-Chip
    expect(table.seats[2]!.stack).toBe(1003);
    expect(table.seats[0]!.stack).toBe(1002);
    expect(table.seats[1]!.stack).toBe(995);
  });

  it("Side-Pot: kurzer All-in gewinnt nur den Hauptpot", () => {
    const { table, events } = makeTable([50, 200, 200]);
    table.startHand(stackDeck([["Kc", "Kd"], ["Qc", "Qd"], ["Ah", "Ad"]], ["2s", "7h", "9c", "Jd", "3s"]));
    table.act("p0", { type: "allin" });
    table.act("p1", { type: "allin" });
    table.act("p2", { type: "call" });
    expect(table.handInProgress).toBe(false);
    expect(table.board).toHaveLength(5);
    expect(table.seats.map((s) => s!.stack)).toEqual([150, 300, 0]);
    expect(table.lastHand!.pots.map((p) => p.amount)).toEqual([150, 300]);
    expect(events.filter((e) => e.type === "playerBusted")).toEqual([{ type: "playerBusted", playerId: "p2", seat: 2 }]);
  });

  it("Spieler verlässt den Tisch während der Hand: wird gefoldet und danach entfernt", () => {
    const { table } = makeTable([1000, 1000, 1000]);
    table.startHand();
    table.standUp("p1"); // nicht am Zug
    expect(table.seats[1]!.folded).toBe(true);
    table.act("p0", { type: "fold" });
    expect(table.handInProgress).toBe(false);
    expect(table.seats[1]).toBeNull();
    expect(table.seats[2]!.stack).toBe(1005);
  });
});
