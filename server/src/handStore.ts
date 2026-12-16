import type { SupabaseClient } from "@supabase/supabase-js";
import { computeStats, redactHistory, type HandHistory } from "@pokerhome/poker-engine";

export interface HandMeta {
  roomId: string;
  groupId: string | null;
}

export interface HandStore {
  save(history: HandHistory, meta: HandMeta): Promise<void>;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

/** Zeilen für die Datenbank: öffentlicher Verlauf ohne verdeckte Karten + Kennzahlen pro Spieler. */
export function toRows(h: HandHistory, meta: HandMeta) {
  const stats = computeStats([h]);
  const publicHistory = redactHistory(h, null);
  const realPlayers = h.players.filter((p) => UUID.test(p.playerId));
  return {
    hand: {
      id: h.handId,
      room_id: meta.roomId,
      group_id: meta.groupId,
      hand_number: h.handNumber,
      started_at: h.startedAt,
      ended_at: h.endedAt,
      small_blind_chips: h.smallBlind,
      big_blind_chips: h.bigBlind,
      ante_chips: h.ante,
      board: h.board,
      total_pot_chips: h.pots.reduce((s, p) => s + p.amount, 0),
      history: publicHistory,
    },
    players: realPlayers.map((p) => {
      const s = stats.get(p.playerId)!;
      return {
        hand_id: h.handId,
        user_id: p.playerId,
        group_id: meta.groupId,
        seat: p.seat,
        display_name: p.name,
        start_stack_chips: p.startStack,
        end_stack_chips: p.endStack,
        net_chips: p.net,
        vpip: s.vpipHands > 0,
        pfr: s.pfrHands > 0,
        won: s.handsWon > 0,
        went_to_showdown: s.showdownsSeen > 0,
        won_at_showdown: s.showdownsWon > 0,
        amount_won_chips: s.biggestPotWon,
        played_at: h.endedAt,
      };
    }),
    holeCards: realPlayers.map((p) => ({ hand_id: h.handId, user_id: p.playerId, cards: p.holeCards })),
  };
}

export class SupabaseHandStore implements HandStore {
  constructor(private readonly db: SupabaseClient) {}

  async save(h: HandHistory, meta: HandMeta): Promise<void> {
    const rows = toRows(h, meta);
    if (rows.players.length === 0) return; // nur Gäste am Tisch: nichts speichern
    const r1 = await this.db.from("online_hands").insert(rows.hand);
    if (r1.error) throw r1.error;
    const r2 = await this.db.from("online_hand_players").insert(rows.players);
    if (r2.error) throw r2.error;
    const r3 = await this.db.from("online_hand_hole_cards").insert(rows.holeCards);
    if (r3.error) throw r3.error;
  }
}

/** Für Entwicklung und Tests. */
export class MemoryHandStore implements HandStore {
  readonly saved: { history: HandHistory; meta: HandMeta }[] = [];
  async save(history: HandHistory, meta: HandMeta) {
    this.saved.push({ history, meta });
  }
}
