import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { boot, type ColyseusTestServer } from "@colyseus/testing";
import { server } from "../src/app.js";
import { roomDeps, type PokerRoom } from "../src/PokerRoom.js";
import { MemoryHandStore } from "../src/handStore.js";

const store = new MemoryHandStore();
roomDeps.auth = { allowGuests: true, supabase: null, groupMembersTable: "group_members" };
roomDeps.store = store;

const wait = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function until(cond: () => boolean, ms = 5000) {
  const start = Date.now();
  while (!cond()) {
    if (Date.now() - start > ms) throw new Error("Zeitüberschreitung");
    await wait(20);
  }
}

describe("PokerRoom", () => {
  let colyseus: ColyseusTestServer;
  beforeAll(async () => {
    colyseus = await boot(server);
  });
  afterAll(async () => colyseus.shutdown());
  beforeEach(async () => {
    store.saved.length = 0;
    await colyseus.cleanup();
  });

  // Pause vor der ersten Hand lang genug, damit beide Clients ihre Handler registriert haben,
  // bevor "holeCards" kommt (sonst geht die Nachricht unter langsamen CI-Runnern verloren).
  async function setup() {
    const room = await colyseus.createRoom<PokerRoom>("holdem", { smallBlind: 5, bigBlind: 10, startingStack: 500, handPauseMs: 300 });
    const anna = await colyseus.connectTo(room, { guestName: "Anna", guestId: "anna" });
    const anna_cards: string[][] = [];
    anna.onMessage("holeCards", (c: string[]) => anna_cards.push(c));
    const ben = await colyseus.connectTo(room, { guestName: "Ben", guestId: "ben" });
    const ben_cards: string[][] = [];
    ben.onMessage("holeCards", (c: string[]) => ben_cards.push(c));
    for (const c of [anna, ben]) {
      c.onMessage("*", () => {});
    }
    return { room, anna, ben, anna_cards, ben_cards };
  }

  it("setzt Spieler mit Spielgeld an den Tisch und startet eine Hand", async () => {
    const { room, anna_cards, ben_cards } = await setup();
    await until(() => room.state.street === "preflop");
    expect(room.state.players.size).toBe(2);
    expect(room.state.players.get("guest:anna")!.stack + room.state.players.get("guest:ben")!.stack + room.state.pot).toBe(1000);
    await until(() => anna_cards.length === 1 && ben_cards.length === 1);
    // Jeder sieht nur seine eigenen Karten
    expect(anna_cards[0]).toHaveLength(2);
    expect(anna_cards[0]).not.toEqual(ben_cards[0]);
    // Öffentlicher Zustand enthält keine Handkarten
    const publicState = JSON.stringify(room.state.toJSON());
    for (const card of [...anna_cards[0], ...ben_cards[0]]) expect(publicState).not.toContain(`"${card}"`);
    expect(room.state.players.get("guest:anna")!.shownCards.length).toBe(0);
  });

  it("verarbeitet Aktionen, beendet die Hand und speichert den Handverlauf", async () => {
    const { room, anna, ben } = await setup();
    await until(() => room.state.street === "preflop");
    const toAct = room.state.toActSeat;
    const actor = [...room.state.players.values()].find((p) => p.seat === toAct)!;
    const client = actor.playerId === "guest:anna" ? anna : ben;
    const ended = new Promise<any>((r) => (actor.playerId === "guest:anna" ? ben : anna).onMessage("handEnded", r));
    client.send("action", { type: "fold" });
    const history = await ended;
    expect(history.handNumber).toBe(1);
    // Small Blind foldet heads-up: nicht gecallter Big Blind geht zurück, Pot = 2 × Small Blind
    expect(history.pots[0].amount).toBe(10);
    // Gegner sieht die gefoldeten Karten nicht
    const folded = history.players.find((p: any) => p.playerId === actor.playerId);
    expect(folded.holeCards).toEqual([]);
    // (Räume aus vorherigen Tests können beim Aufräumen noch Hände beenden, daher nach Raum filtern)
    await until(() => store.saved.some((x) => x.meta.roomId === room.roomId));
    expect(room.state.lastHandSummary).toContain("gewinnt 10");
  });

  it("schickt Fehler bei ungültiger Aktion", async () => {
    const { room, anna, ben } = await setup();
    await until(() => room.state.street === "preflop");
    const notToAct = [...room.state.players.values()].find((p) => p.seat !== room.state.toActSeat)!;
    const client = notToAct.playerId === "guest:anna" ? anna : ben;
    const err = new Promise<any>((r) => client.onMessage("error", r));
    client.send("action", { type: "check" });
    expect((await err).message).toBe("Du bist nicht am Zug");
  });

  it("Spieler, der geht und wiederkommt, bekommt seinen alten Stack (kein Gratis-Nachfüllen)", async () => {
    const { room, anna } = await setup();
    await until(() => room.state.street === "preflop");
    await anna.leave();
    await until(() => !room.state.players.has("guest:anna"));
    await until(() => room.state.street === "idle");
    const ben = room.state.players.get("guest:ben")!;
    expect(ben.stack).toBeGreaterThan(500);
    const back = await colyseus.connectTo(room, { guestName: "Anna", guestId: "anna" });
    back.onMessage("*", () => {});
    await until(() => room.state.players.has("guest:anna"));
    expect(room.state.players.get("guest:anna")!.stack).toBeLessThan(500);
  });
});
