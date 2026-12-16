import { defineRoom, defineServer } from "colyseus";
import { PokerRoom } from "./PokerRoom.js";
import { TournamentRoom } from "./TournamentRoom.js";

export const server = defineServer({
  rooms: {
    /** Cash-Tisch mit Spielgeld. Clients erstellen/treten bei mit { groupId, variant, smallBlind, bigBlind, ... }. */
    holdem: defineRoom(PokerRoom).filterBy(["groupId", "variant"]),
    /** Sit & Go mit steigenden Blinds (Stufe 3). joinOrCreate pro Gruppe; nach dem Start ist der Raum gesperrt, dann entsteht ein neuer. */
    tournament: defineRoom(TournamentRoom).filterBy(["groupId"]),
  },
});
