/**
 * Preisverteilung in Spielgeld/Punkten (KEIN Echtgeld).
 * Gibt Prozentanteile pro Platz zurück (Summe 100).
 */
export function payoutPercentages(entrants: number): number[] {
  if (entrants <= 1) return [100];
  if (entrants <= 4) return [100];
  if (entrants <= 6) return [65, 35];
  if (entrants <= 10) return [50, 30, 20];
  if (entrants <= 18) return [40, 25, 17, 11, 7];
  if (entrants <= 27) return [35, 22, 15, 11, 8, 5, 4];
  // ca. 15 % bezahlte Plätze, geometrisch abfallend
  const paid = Math.max(9, Math.round(entrants * 0.15));
  const ratio = 0.78;
  const raw = Array.from({ length: paid }, (_, i) => Math.pow(ratio, i));
  const sum = raw.reduce((a, b) => a + b, 0);
  return normalizeTo100(raw.map((r) => (r / sum) * 100));
}

function normalizeTo100(p: number[]): number[] {
  const rounded = p.map((x) => Math.round(x * 10) / 10);
  const diff = Math.round((100 - rounded.reduce((a, b) => a + b, 0)) * 10) / 10;
  rounded[0] = Math.round((rounded[0] + diff) * 10) / 10;
  return rounded;
}

/** Verteilt einen Preispool (ganze Chips) nach Prozenten; Rest geht an Platz 1. */
export function distributePrizePool(pool: number, percentages: number[]): number[] {
  const amounts = percentages.map((p) => Math.floor((pool * p) / 100));
  const rest = pool - amounts.reduce((a, b) => a + b, 0);
  amounts[0] += rest;
  return amounts;
}
