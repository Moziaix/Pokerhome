import { defineRoom, defineServer } from "colyseus";
import { PokerRoom } from "./PokerRoom.js";

export const server = defineServer({
  rooms: {
    /** Texas Hold'em mit Spielgeld. Clients erstellen/treten bei mit { groupId, smallBlind, bigBlind, ... }. */
    holdem: defineRoom(PokerRoom).filterBy(["groupId"]),
  },
});
