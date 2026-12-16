import { describe, expect, it } from "vitest";
import { evaluateOmaha, fullDeck, HandCategory, PokerTable, type TableEvent } from "../src/index.js";

/** Deck für Omaha: n Handkarten je Spieler (Ausgabe rundenweise ab links vom Button), dann Board mit Burn-Karten. */
function omahaDeck(hole: string[][], board: string[]): string[] {
  const used = new Set([...hole.flat(), ...board]);
  const spare = fullDeck().filter((c) => !used.has(c));
  const deck: string[] = [];
  for (let r = 0; r < hole[0].length; r++) for (const h of hole) deck.push(h[r]);
  deck.push(spare.pop()!, board[0], board[1], board[2], spare.pop()!, board[3], spare.pop()!, board[4]);
  return [...deck, ...spare];
}

function makeOmaha(stacks: number[], variant: "omaha" | "omaha5" = "omaha") {
  const table = new PokerTable({ maxSeats: Math.max(2, stacks.length), smallBlind: 5, bigBlind: 10, variant, idFactory: () => "h", now: () => 0 });
  const events: TableEvent[] = [];
  table.on((e) => events.push(e));
  stacks.forEach((s, i) => table.sitDown(i, `p${i}`, `Spieler ${i}`, s));
  return { table, events };
}
const toAct = (t: PokerTable) => t.seats[t.toActSeat]!.playerId;

describe("evaluateOmaha", () => {
  it("genau zwei Handkarten: kein Flush mit nur einer Herz-Karte", () => {
    expect(evaluateOmaha(["Ah", "Ks", "Qc", "Jd"], ["2h", "7h", "9h", "Th", "3s"]).category).not.toBe(HandCategory.Flush);
    expect(evaluateOmaha(["Ah", "Kh", "Qc", "Jd"], ["2h", "7h", "9h", "Ts", "3s"]).category).toBe(HandCategory.Flush);
  });
  it("genau drei Boardkarten: Vierling auf dem Board zählt nicht", () => {
    expect(evaluateOmaha(["2c", "3d", "5h", "7s"], ["As", "Ah", "Ad", "Ac", "Ks"]).category).toBe(HandCategory.Trips);
  });
  it("kein Full House mit drei Handkarten", () => {
    expect(evaluateOmaha(["Kc", "8d", "8h", "3s"], ["Ks", "Kd", "7c", "2h", "9s"]).category).toBe(HandCategory.Trips);
  });
  it("PLO5 mit 5 Handkarten", () => {
    expect(evaluateOmaha(["Kc", "8d", "8h", "3s", "Ah"], ["Ks", "Kd", "7c", "2h", "9s"]).category).toBe(HandCategory.Trips);
  });
});

describe("Omaha-Tisch (Pot-Limit)", () => {
  it("teilt 4 bzw. 5 Handkarten aus", () => {
    for (const [variant, n] of [["omaha", 4], ["omaha5", 5]] as const) {
      const { table, events } = makeOmaha([1000, 1000, 1000], variant);
      table.startHand();
      const hole = events.filter((e) => e.type === "holeCards");
      expect(hole).toHaveLength(3);
      for (const e of hole) if (e.type === "holeCards") expect(e.cards).toHaveLength(n);
    }
  });

  it("Preflop-Pot-Raise bei 5/10 ist 35 (3 Spieler, UTG)", () => {
    const { table } = makeOmaha([1000, 1000, 1000]);
    table.startHand();
    const legal = table.legalActions(toAct(table))!;
    // Call 10 -> Pot 25, Raise um 25 -> auf 35
    expect(legal.maxRaiseTo).toBe(35);
    expect(legal.minRaiseTo).toBe(20);
    expect(() => table.act(toAct(table), { type: "raise", amount: 40 })).toThrow(/Pot-Limit/);
    table.act(toAct(table), { type: "raise", amount: 35 });
    // SB: Pot = 35+5+10 = 50, zu callen 30 -> 35 + 50 + 30 = 115
    expect(table.legalActions(toAct(table))!.maxRaiseTo).toBe(115);
  });

  it("'allin' wird bei Pot-Limit auf den Pot begrenzt", () => {
    const { table, events } = makeOmaha([1000, 1000, 1000]);
    table.startHand();
    table.act(toAct(table), { type: "allin" });
    const a = events.filter((e) => e.type === "action").at(-1)!;
    expect(a.type === "action" && a.betTo).toBe(35);
    expect(a.type === "action" && a.action).toBe("raise");
  });

  it("kurzer Stack darf All-in gehen, auch unter dem Pot-Limit", () => {
    const { table, events } = makeOmaha([30, 1000, 1000]);
    table.startHand(); // Button = Sitz 0 handelt bei 3 Spielern preflop zuerst
    expect(toAct(table)).toBe("p0");
    expect(table.legalActions("p0")!.maxRaiseTo).toBe(30);
    table.act("p0", { type: "allin" });
    const a = events.filter((e) => e.type === "action").at(-1)!;
    expect(a.type === "action" && a.action).toBe("allin");
    expect(table.seats[0]!.allIn).toBe(true);
  });

  it("Showdown nach Omaha-Regeln: 2+3 entscheidet", () => {
    const { table, events } = makeOmaha([1000, 1000]);
    // Heads-up: Button (Sitz 0) = SB, Ausgabe beginnt links vom Button (Sitz 1)
    const p1 = ["Ah", "Ks", "Qc", "Jd"]; // nur 1 Herz -> kein Flush, nur Ass hoch
    const p0 = ["Jc", "3d", "8s", "8c"]; // Paar Achter
    table.startHand(omahaDeck([p1, p0], ["2h", "7h", "4h", "Th", "5s"]));
    // alle checken/callen bis zum Ende
    while (table.handInProgress) {
      const pid = toAct(table);
      const l = table.legalActions(pid)!;
      table.act(pid, { type: l.canCheck ? "check" : "call" });
    }
    const sd = events.find((e) => e.type === "showdown");
    expect(sd && sd.type === "showdown" && sd.entries.find((x) => x.playerId === "p0")!.handName).toBe("Ein Paar");
    const pots = events.filter((e) => e.type === "potAwarded");
    expect(pots[0].type === "potAwarded" && pots[0].pot.winners[0].playerId).toBe("p0");
    expect(table.lastHand!.variant).toBe("omaha");
  });

  it("Hold'em bleibt No-Limit", () => {
    const t = new PokerTable({ maxSeats: 3, smallBlind: 5, bigBlind: 10 });
    ["a", "b", "c"].forEach((p, i) => t.sitDown(i, p, p, 1000));
    t.startHand();
    expect(t.legalActions(t.seats[t.toActSeat]!.playerId)!.maxRaiseTo).toBe(1000);
  });
});
