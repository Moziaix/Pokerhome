/**
 * Saison-Ligen für Freundesgruppen.
 * Jedes Spiel (Turnier oder Home-Game) liefert eine Platzierung pro Teilnehmer.
 * Punkte nach Platz und Teilnehmerzahl; optional zählen nur die besten N Abende.
 *
 * Wichtig (Projekt-Grundregel): Liga-Punkte sind reine Punkte, keine Geldbeträge,
 * und werden nie mit dem Schulden-/Abrechnungs-Zähler aus Stufe 1 verrechnet.
 */
export interface GameResult {
  gameId: string;
  /** ISO-Datum */
  playedAt: string;
  kind: "tournament" | "homegame" | "online";
  /** Platzierungen, Index 0 = Platz 1. Gleichstand: gleiche Zahl in `places` */
  standings: { playerId: string; place: number; knockouts?: number }[];
}

export type PointsFormula = "f1" | "linear" | "sqrt";

export interface LeagueConfig {
  seasonId: string;
  name: string;
  startsAt: string;
  endsAt: string;
  formula: PointsFormula;
  /** nur die besten N Ergebnisse zählen (0 = alle) */
  bestOf: number;
  /** Bonuspunkte pro Knockout */
  knockoutBonus: number;
  /** Teilnahmepunkte pro Abend */
  participationPoints: number;
}

const F1 = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];

/** Punkte für einen Platz bei n Teilnehmern. */
export function pointsFor(place: number, n: number, formula: PointsFormula): number {
  if (place < 1 || place > n) return 0;
  switch (formula) {
    case "f1":
      return F1[place - 1] ?? 0;
    case "linear":
      return n - place + 1;
    case "sqrt":
      // klassische Home-Game-Liga-Formel: mehr Teilnehmer = mehr Punkte
      return Math.round((10 * Math.sqrt(n)) / Math.sqrt(place) * 10) / 10;
  }
}

export interface StandingRow {
  playerId: string;
  points: number;
  gamesPlayed: number;
  countedGames: number;
  wins: number;
  podiums: number;
  bestPlace: number;
  averagePlace: number;
  knockouts: number;
  rank: number;
}

export function computeStandings(config: LeagueConfig, results: GameResult[]): StandingRow[] {
  const inSeason = results.filter(
    (r) => r.playedAt >= config.startsAt && r.playedAt <= config.endsAt,
  );
  const perPlayer = new Map<string, { scores: number[]; places: number[]; kos: number }>();

  for (const g of inSeason) {
    const n = g.standings.length;
    // Gleichstand: Punkte der belegten Plätze mitteln
    const byPlace = new Map<number, number>();
    for (const s of g.standings) byPlace.set(s.place, (byPlace.get(s.place) ?? 0) + 1);
    for (const s of g.standings) {
      const tied = byPlace.get(s.place)!;
      let sum = 0;
      for (let p = s.place; p < s.place + tied; p++) sum += pointsFor(p, n, config.formula);
      const ko = s.knockouts ?? 0;
      const score = sum / tied + config.participationPoints + ko * config.knockoutBonus;
      const row = perPlayer.get(s.playerId) ?? { scores: [], places: [], kos: 0 };
      row.scores.push(score);
      row.places.push(s.place);
      row.kos += ko;
      perPlayer.set(s.playerId, row);
    }
  }

  const rows: StandingRow[] = [...perPlayer.entries()].map(([playerId, d]) => {
    const sorted = [...d.scores].sort((a, b) => b - a);
    const counted = config.bestOf > 0 ? sorted.slice(0, config.bestOf) : sorted;
    return {
      playerId,
      points: Math.round(counted.reduce((a, b) => a + b, 0) * 10) / 10,
      gamesPlayed: d.scores.length,
      countedGames: counted.length,
      wins: d.places.filter((p) => p === 1).length,
      podiums: d.places.filter((p) => p <= 3).length,
      bestPlace: Math.min(...d.places),
      averagePlace: Math.round((d.places.reduce((a, b) => a + b, 0) / d.places.length) * 100) / 100,
      knockouts: d.kos,
      rank: 0,
    };
  });

  // Tiebreak: Punkte, Siege, Podien, Ø-Platz (niedriger besser)
  rows.sort(
    (a, b) =>
      b.points - a.points || b.wins - a.wins || b.podiums - a.podiums || a.averagePlace - b.averagePlace,
  );
  rows.forEach((r, i) => {
    const prev = rows[i - 1];
    const same =
      prev &&
      prev.points === r.points &&
      prev.wins === r.wins &&
      prev.podiums === r.podiums &&
      prev.averagePlace === r.averagePlace;
    r.rank = same ? prev.rank : i + 1;
  });
  return rows;
}

/** Saison-Titel/Auszeichnungen für die Saisonabschluss-Ansicht. */
export function seasonAwards(rows: StandingRow[]): { title: string; playerId: string }[] {
  if (rows.length === 0) return [];
  const awards = [{ title: "Saisonsieger", playerId: rows[0].playerId }];
  const mostWins = [...rows].sort((a, b) => b.wins - a.wins)[0];
  if (mostWins.wins > 0) awards.push({ title: "Meiste Siege", playerId: mostWins.playerId });
  const ironman = [...rows].sort((a, b) => b.gamesPlayed - a.gamesPlayed)[0];
  awards.push({ title: "Dauergast (meiste Abende)", playerId: ironman.playerId });
  const hitman = [...rows].sort((a, b) => b.knockouts - a.knockouts)[0];
  if (hitman.knockouts > 0) awards.push({ title: "Kopfgeldjäger (meiste Knockouts)", playerId: hitman.playerId });
  return awards;
}
