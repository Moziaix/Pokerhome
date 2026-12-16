import type { SupabaseClient } from "@supabase/supabase-js";

/** Ergebnis eines Turniers in Spielgeld/Punkten (nie Echtgeld, keine Verbindung zum Schulden-Zähler). */
export interface TournamentRecord {
  id: string;
  roomId: string;
  groupId: string | null;
  leagueSeasonId: string | null;
  name: string;
  variant: string;
  startingStack: number;
  buyIn: number;
  prizePool: number;
  startedAt: string;
  finishedAt: string;
  structure: unknown;
  results: {
    playerId: string;
    name: string;
    place: number;
    prize: number;
    rebuys: number;
    knockouts: number;
  }[];
}

export interface TournamentStore {
  save(record: TournamentRecord): Promise<void>;
}

const UUID = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function toTournamentRows(r: TournamentRecord) {
  const real = r.results.filter((x) => UUID.test(x.playerId));
  return {
    tournament: {
      id: r.id,
      room_id: r.roomId,
      group_id: r.groupId,
      league_season_id: r.leagueSeasonId,
      name: r.name,
      variant: r.variant,
      starting_stack_chips: r.startingStack,
      buy_in_chips: r.buyIn,
      prize_pool_chips: r.prizePool,
      entrants: r.results.length,
      structure: r.structure,
      started_at: r.startedAt,
      finished_at: r.finishedAt,
    },
    results: real.map((x) => ({
      tournament_id: r.id,
      user_id: x.playerId,
      display_name: x.name,
      place: x.place,
      prize_chips: x.prize,
      rebuys: x.rebuys,
      knockouts: x.knockouts,
    })),
    leagueResults:
      r.leagueSeasonId && r.groupId
        ? real.map((x) => ({
            season_id: r.leagueSeasonId,
            source: "tournament",
            source_id: r.id,
            played_on: r.finishedAt.slice(0, 10),
            user_id: x.playerId,
            place: x.place,
            entrants: r.results.length,
            knockouts: x.knockouts,
          }))
        : [],
  };
}

export class SupabaseTournamentStore implements TournamentStore {
  constructor(private readonly db: SupabaseClient) {}

  async save(r: TournamentRecord): Promise<void> {
    const rows = toTournamentRows(r);
    if (rows.results.length === 0) return; // nur Gäste: nichts speichern
    // Liga nur, wenn sie zur Gruppe des Tisches gehört (Service-Role umgeht RLS, daher hier prüfen)
    let league: { season_id: string | null; source: string; source_id: string; played_on: string; member_id: string; place: number; entrants: number; knockouts: number }[] = [];
    if (rows.leagueResults.length) {
      const { data: season, error } = await this.db
        .from("league_seasons")
        .select("id")
        .eq("id", r.leagueSeasonId!)
        .eq("group_id", r.groupId!)
        .maybeSingle();
      if (error) throw error;
      if (season) {
        // Liga zählt pro Gruppenmitglied (auch Gäste ohne Konto können in der Liga stehen)
        const { data: members, error: mErr } = await this.db
          .from("group_members")
          .select("id, user_id")
          .eq("group_id", r.groupId!)
          .in("user_id", rows.leagueResults.map((x) => x.user_id));
        if (mErr) throw mErr;
        const byUser = new Map((members ?? []).map((m: { id: string; user_id: string }) => [m.user_id, m.id]));
        league = rows.leagueResults
          .filter((x) => byUser.has(x.user_id))
          .map(({ user_id, ...x }) => ({ ...x, member_id: byUser.get(user_id)! }));
      } else {
        rows.tournament.league_season_id = null;
      }
    }
    const r1 = await this.db.from("tournaments").insert(rows.tournament);
    if (r1.error) throw r1.error;
    const r2 = await this.db.from("tournament_results").insert(rows.results);
    if (r2.error) throw r2.error;
    if (league.length) {
      const r3 = await this.db.from("league_results").insert(league);
      if (r3.error) throw r3.error;
    }
  }
}

export class MemoryTournamentStore implements TournamentStore {
  readonly saved: TournamentRecord[] = [];
  async save(record: TournamentRecord) {
    this.saved.push(record);
  }
}
