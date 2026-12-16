/** Blind-Struktur für Turniere (Sit & Go / Freundesturnier). */
export interface BlindLevel {
  level: number;
  smallBlind: number;
  bigBlind: number;
  ante: number;
  /** Dauer in Minuten (zeitbasiert) */
  minutes: number;
  /** Optional: Pause nach diesem Level, in Minuten */
  breakAfterMinutes?: number;
}

export type TournamentSpeed = "turbo" | "normal" | "deep";

/** Rundet auf "schöne" Chip-Werte (25, 50, 100, 200, 300, 400, 500, 600, 800, 1000 …). */
export function niceRound(v: number): number {
  if (v <= 25) return Math.max(5, Math.round(v / 5) * 5);
  if (v <= 100) return Math.round(v / 25) * 25;
  if (v <= 1000) return Math.round(v / 100) * 100;
  if (v <= 10000) return Math.round(v / 500) * 500;
  return Math.round(v / 1000) * 1000;
}

/**
 * Erzeugt eine Blind-Struktur, die grob in der Zieldauer endet.
 * Faustregel: Turnier ist "durch", wenn der Big Blind ca. Gesamtstack/10 erreicht.
 */
export function generateBlindStructure(opts: {
  startingStack: number;
  players: number;
  targetMinutes: number;
  speed?: TournamentSpeed;
  withAnte?: boolean;
  breakEveryLevels?: number;
}): BlindLevel[] {
  const speed = opts.speed ?? "normal";
  const minutesPerLevel = { turbo: 6, normal: 12, deep: 20 }[speed];
  const levelsNeeded = Math.max(4, Math.round(opts.targetMinutes / minutesPerLevel));
  const startBB = niceRound(Math.max(10, opts.startingStack / (speed === "deep" ? 200 : 100)));
  const finalBB = (opts.startingStack * opts.players) / 10;
  const growth = Math.pow(finalBB / startBB, 1 / Math.max(1, levelsNeeded - 1));

  const levels: BlindLevel[] = [];
  let prevBB = 0;
  for (let i = 0; i < levelsNeeded + 4; i++) {
    let bb = niceRound(startBB * Math.pow(growth, i));
    if (bb % 2 !== 0) bb += 1;
    if (bb <= prevBB) bb = niceRound(prevBB * 1.25) > prevBB ? niceRound(prevBB * 1.25) : prevBB * 2;
    prevBB = bb;
    const sb = bb / 2;
    const ante = opts.withAnte && i >= 3 ? niceRound(bb / 8) : 0;
    const lvl: BlindLevel = { level: i + 1, smallBlind: sb, bigBlind: bb, ante, minutes: minutesPerLevel };
    if (opts.breakEveryLevels && (i + 1) % opts.breakEveryLevels === 0) lvl.breakAfterMinutes = 5;
    levels.push(lvl);
  }
  return levels;
}

/** Welches Level gilt nach `elapsedMinutes` (Pausen eingerechnet)? */
export function levelAt(
  structure: BlindLevel[],
  elapsedMinutes: number,
): { level: BlindLevel; onBreak: boolean; minutesLeft: number } {
  let t = 0;
  for (const lvl of structure) {
    if (elapsedMinutes < t + lvl.minutes) {
      return { level: lvl, onBreak: false, minutesLeft: t + lvl.minutes - elapsedMinutes };
    }
    t += lvl.minutes;
    if (lvl.breakAfterMinutes) {
      if (elapsedMinutes < t + lvl.breakAfterMinutes) {
        return { level: lvl, onBreak: true, minutesLeft: t + lvl.breakAfterMinutes - elapsedMinutes };
      }
      t += lvl.breakAfterMinutes;
    }
  }
  const last = structure[structure.length - 1];
  return { level: last, onBreak: false, minutesLeft: 0 };
}
