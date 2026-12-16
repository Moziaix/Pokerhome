import { describe, expect, it } from "vitest";
import { PokerTable, seededRng, type PlayerAction } from "../src/index.js";

describe("Zufallsspiele (Fuzz)", () => {
  it.each(["holdem", "omaha", "omaha5"] as const)("1.000 Hände %s mit zufälligen legalen Aktionen: Chips bleiben erhalten, keine Fehler", (variant) => {
    for (let seed = 1; seed <= 20; seed++) {
      const rng = seededRng(seed);
      const players = 2 + Math.floor(rng() * 5);
      const table = new PokerTable({ maxSeats: 6, smallBlind: 5, bigBlind: 10, ante: seed % 3 === 0 ? 1 : 0, rng, variant });
      for (let i = 0; i < players; i++) table.sitDown(i, `p${i}`, `P${i}`, 100 + Math.floor(rng() * 900));
      const total = table.seats.reduce((s, x) => s + (x?.stack ?? 0), 0);

      for (let hand = 0; hand < 50 && table.canStartHand(); hand++) {
        table.startHand();
        let guard = 0;
        while (table.handInProgress) {
          if (++guard > 500) throw new Error("Endlosschleife");
          const s = table.seats[table.toActSeat]!;
          const legal = table.legalActions(s.playerId)!;
          const r = rng();
          let action: PlayerAction;
          if (r < 0.15) action = { type: "fold" };
          else if (r < 0.6) action = legal.canCheck ? { type: "check" } : { type: "call" };
          else if (r < 0.9 && legal.canRaise) {
            const amt = legal.minRaiseTo + Math.floor(rng() * (legal.maxRaiseTo - legal.minRaiseTo + 1));
            action = amt === legal.maxRaiseTo ? { type: "allin" } : { type: legal.isBet ? "bet" : "raise", amount: amt };
          } else if (legal.canRaise || legal.callAmount >= s.stack) action = { type: "allin" };
          else action = legal.canCheck ? { type: "check" } : { type: "call" };
          if (variant !== "holdem" && action.amount !== undefined) expect(action.amount).toBeLessThanOrEqual(legal.maxRaiseTo);
          table.act(s.playerId, action);
          for (const x of table.seats) if (x) expect(x.stack).toBeGreaterThanOrEqual(0);
        }
        const now = table.seats.reduce((s, x) => s + (x?.stack ?? 0), 0);
        expect(now).toBe(total);
        const h = table.lastHand!;
        expect(h.players.reduce((s, p) => s + p.net, 0)).toBe(0);
      }
    }
  });
});
