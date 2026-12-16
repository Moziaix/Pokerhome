import { defineRoom, defineServer } from "colyseus";
import { PokerRoom } from "./PokerRoom.js";
import { TournamentRoom } from "./TournamentRoom.js";

export const server = defineServer({
  rooms: {
    /** Cash-Tisch mit Spielgeld. Clients erstellen/treten bei mit { groupId, variant, smallBlind, bigBlind, ... }. */
    holdem: defineRoom(PokerRoom).filterBy(["groupId", "variant"]),
    /** Sit & Go mit steigenden Blinds (Stufe 3). Neue Turniere per create, Beitritt per joinById. */
    tournament: defineRoom(TournamentRoom),
  },
});
