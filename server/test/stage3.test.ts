import { afterAll, beforeAll, beforeEach, describe, expect, it } from "vitest";
import { boot, type ColyseusTestServer } from "@colyseus/testing";
import { server } from "../src/app.js";
import { roomDeps, type PokerRoom } from "../src/PokerRoom.js";
import { MemoryHandStore } from "../src/handStore.js";
import { tournamentDeps, type TournamentRoom, type TournamentState } from "../src/TournamentRoom.js";
import { MemoryTournamentStore } from "../src/tournamentStore.js";

roomDeps.auth = { allowGuests: true, supabase: null, groupMembersTable: "group_members" };
roomDeps.store = new MemoryHandStore();
const tStore = new MemoryTournamentStore();
tournamentDeps.store = tStore;

const wait = (ms: number) => new Promise((r) => setTimeout(r, ms));
async function until(cond: () => boolean, ms = 8000) {
  const start = Date.now();
  while (!cond()) {
    if (Date.now() - start > ms) throw new Error("Zeitüberschreitung");
    await wait(20);
  }
}

describe("Stufe 3 am Spielserver", () => {
  let colyseus: ColyseusTestServer;
  beforeAll(async () => {
    colyseus = await boot(server);
  });
  afterAll(async () => colyseus.shutdown());
  beforeEach(async () => {
    tStore.saved.length = 0;
    roomDeps.voice = null;
    await colyseus.cleanup();
  });

  it("Omaha-Tisch: 4 Handkarten, Pot-Limit im yourTurn", async () => {
    const room = await colyseus.createRoom<PokerRoom>("holdem", { variant: "omaha", smallBlind: 5, bigBlind: 10, startingStack: 1000, handPauseMs: 400, maxSeats: 3 });
    const cards: string[][] = [];
    const turns: any[] = [];
    const clients = [];
    for (const name of ["anna", "ben", "cora"]) {
      const c = await colyseus.connectTo(room, { guestName: name, guestId: name });
      c.onMessage("holeCards", (x: string[]) => cards.push(x));
      c.onMessage("yourTurn", (l: any) => turns.push(l));
      c.onMessage("*", () => {});
      clients.push(c);
    }
    await until(() => room.state.street === "preflop" && turns.length > 0);
    expect(room.state.variant).toBe("omaha");
    expect(cards.every((c) => c.length === 4)).toBe(true);
    expect(turns[0].maxRaiseTo).toBe(35); // Pot-Raise bei 5/10 mit 3 Spielern
  });

  it("Sprachchat: Token nur mit Konfiguration, Raum = Tisch", async () => {
    const room = await colyseus.createRoom<PokerRoom>("holdem", { handPauseMs: 10_000 });
    const anna = await colyseus.connectTo(room, { guestName: "Anna", guestId: "anna" });
    anna.onMessage("*", () => {});
    const err = new Promise<any>((r) => anna.onMessage("error", r));
    anna.send("voiceToken");
    expect((await err).message).toContain("nicht eingerichtet");

    roomDeps.voice = { url: "wss://voice.example", apiKey: "devkey", apiSecret: "x".repeat(32), ttl: "1h" };
    const got = new Promise<any>((r) => anna.onMessage("voiceToken", r));
    anna.send("voiceToken");
    const v = await got;
    expect(v.url).toBe("wss://voice.example");
    expect(v.room).toBe(`table:${room.roomId}`);
    const payload = JSON.parse(Buffer.from(v.token.split(".")[1], "base64url").toString());
    expect(payload.sub).toBe("guest:anna");
    expect(payload.video.room).toBe(`table:${room.roomId}`);
    expect(payload.video.canPublishSources).toEqual(["microphone"]);
  });

  async function joinTournament(room: TournamentRoom, names: string[], onTurn: (c: any, legal: any) => void) {
    const clients: Record<string, any> = {};
    for (const n of names) {
      const c = await colyseus.connectTo(room, { guestName: n, guestId: n });
      c.onMessage("*", () => {});
      c.onMessage("yourTurn", (legal: any) => onTurn(c, legal));
      clients[n] = c;
    }
    return clients;
  }

  it("Sit & Go: nur Gastgeber startet, alle spielen All-in bis ein Sieger feststeht", async () => {
    const room = await colyseus.createRoom<TournamentRoom>("tournament", { name: "Freitag", startingStack: 200, handPauseMs: 10, maxSeats: 4, levelSeconds: 60 });
    const allIn = (c: any, legal: any) => c.send("action", legal.canRaise ? { type: "allin" } : legal.callAmount > 0 ? { type: "call" } : { type: "check" });
    const clients = await joinTournament(room, ["anna", "ben", "cora"], allIn);
    const st = room.state as TournamentState;
    await wait(100);
    expect(st.status).toBe("registering");
    expect(st.street).toBe("idle"); // vor dem Start wird nicht gegeben

    const err = new Promise<any>((r) => clients.ben.onMessage("error", r));
    clients.ben.send("start");
    expect((await err).message).toContain("Gastgeber");

    const finished = new Promise<any>((r) => clients.cora.onMessage("tournamentFinished", r));
    clients.anna.send("start");
    // Nicht auf "running" warten: Mit All-in-Bots kann das Turnier schon vorbei sein, bevor wir nachsehen
    await until(() => st.status !== "registering");
    expect(st.level).toBeGreaterThanOrEqual(1);
    expect(st.entrants).toBe(3);

    const res = await finished;
    expect(res.results.map((r: any) => r.place)).toEqual([1, 2, 3]);
    expect(res.results[0].knockouts).toBeGreaterThanOrEqual(1);
    expect(st.status).toBe("finished");
    await until(() => tStore.saved.length === 1);
    expect(tStore.saved[0].results).toHaveLength(3);

    // Nach dem Start kann niemand mehr beitreten
    await expect(colyseus.sdk.joinById(room.roomId, { guestName: "Dora", guestId: "dora" })).rejects.toThrow();
  });

  it("Rebuy-Phase: wer ausscheidet, bekommt ein Angebot und kann nachkaufen", async () => {
    const room = await colyseus.createRoom<TournamentRoom>("tournament", {
      startingStack: 100, handPauseMs: 300, maxSeats: 2, levelSeconds: 600, rebuyUntilLevel: 3, maxRebuys: 1, rebuySeconds: 5, autoStartPlayers: 2,
    });
    // handPauseMs 300: Autostart passiert im onJoin des 2. Spielers; die Pause gibt dessen Client
    // Zeit, seine Handler zu registrieren, bevor die erste Hand kommt.
    const offers: string[] = [];
    const allIn = (c: any, legal: any) => c.send("action", legal.canRaise ? { type: "allin" } : legal.callAmount > 0 ? { type: "call" } : { type: "check" });
    const clients = await joinTournament(room, ["anna", "ben"], allIn);
    for (const [n, c] of Object.entries(clients)) {
      c.onMessage("rebuyOffer", () => {
        offers.push(n);
        c.send("rebuy");
      });
    }
    const st = room.state as TournamentState;
    await until(() => st.status !== "registering"); // Autostart bei 2 Spielern
    await until(() => offers.length >= 1);
    // Nach einem Rebuy geht es weiter; spätestens nach dem zweiten Aus ist Schluss (max. 1 Rebuy)
    await until(() => st.status === "finished", 15000);
    expect(offers.length).toBeGreaterThanOrEqual(1);
    const saved = tStore.saved.at(-1)!;
    expect(saved.results.reduce((n, r) => n + r.rebuys, 0)).toBe(offers.length);
  });
});

describe("Turnier-Speicherung", () => {
  it("Zeilen: Gäste werden nicht gespeichert, Liga nur mit Gruppe", async () => {
    const { toTournamentRows } = await import("../src/tournamentStore.js");
    const uid = "00000000-0000-0000-0000-0000000000aa";
    const base = {
      id: "t1", roomId: "r", groupId: "g", leagueSeasonId: "s", name: "T", variant: "holdem",
      startingStack: 1000, buyIn: 0, prizePool: 0, startedAt: "2027-01-01T20:00:00Z", finishedAt: "2027-01-01T22:00:00Z", structure: [],
      results: [
        { playerId: uid, name: "Anna", place: 1, prize: 0, rebuys: 0, knockouts: 1 },
        { playerId: "guest:ben", name: "Ben", place: 2, prize: 0, rebuys: 0, knockouts: 0 },
      ],
    };
    const rows = toTournamentRows(base);
    expect(rows.results).toHaveLength(1);
    expect(rows.tournament.entrants).toBe(2);
    expect(rows.leagueResults).toEqual([
      { season_id: "s", source: "tournament", source_id: "t1", played_on: "2027-01-01", user_id: uid, place: 1, entrants: 2, knockouts: 1 },
    ]);
    expect(toTournamentRows({ ...base, groupId: null }).leagueResults).toEqual([]);
  });
});
