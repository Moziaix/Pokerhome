/**
 * Tisch-Verwaltung für Multi-Table-Turniere: Sitzplatzvergabe, Ausgleich, Zusammenlegen.
 */
export interface TableState {
  tableId: string;
  playerIds: string[];
}

export interface Move {
  playerId: string;
  fromTable: string;
  toTable: string;
}

export function seatPlayers(
  playerIds: string[],
  maxPerTable: number,
  rng: () => number = Math.random,
): TableState[] {
  const shuffled = [...playerIds];
  for (let i = shuffled.length - 1; i > 0; i--) {
    const j = Math.floor(rng() * (i + 1));
    [shuffled[i], shuffled[j]] = [shuffled[j], shuffled[i]];
  }
  const tableCount = Math.max(1, Math.ceil(shuffled.length / maxPerTable));
  const tables: TableState[] = Array.from({ length: tableCount }, (_, i) => ({
    tableId: `T${i + 1}`,
    playerIds: [],
  }));
  shuffled.forEach((p, i) => tables[i % tableCount].playerIds.push(p));
  return tables;
}

/**
 * Gleicht Tische aus: erst zusammenlegen, wenn die Spieler auf weniger Tische passen,
 * dann vom vollsten zum leersten verschieben, bis die Differenz ≤ 1 ist.
 * Verändert `tables` nicht, sondern gibt neuen Zustand + Züge zurück.
 */
export function balanceTables(
  tables: TableState[],
  maxPerTable: number,
): { tables: TableState[]; moves: Move[] } {
  let state = tables.map((t) => ({ tableId: t.tableId, playerIds: [...t.playerIds] }));
  const moves: Move[] = [];
  const total = state.reduce((n, t) => n + t.playerIds.length, 0);
  const needed = Math.max(1, Math.ceil(total / maxPerTable));

  // Zusammenlegen: die größten Tische bleiben, die kleinsten werden aufgelöst
  // (so müssen möglichst wenige Spieler umziehen)
  if (state.length > needed) {
    state.sort((a, b) => b.playerIds.length - a.playerIds.length);
    const broken = state.splice(needed);
    for (const t of broken) {
      for (const p of t.playerIds) {
        state.sort((a, b) => a.playerIds.length - b.playerIds.length);
        state[0].playerIds.push(p);
        moves.push({ playerId: p, fromTable: t.tableId, toTable: state[0].tableId });
      }
    }
  }

  // Ausgleichen
  for (;;) {
    state.sort((a, b) => b.playerIds.length - a.playerIds.length);
    const full = state[0];
    const empty = state[state.length - 1];
    if (full.playerIds.length - empty.playerIds.length <= 1) break;
    const p = full.playerIds.pop()!;
    empty.playerIds.push(p);
    moves.push({ playerId: p, fromTable: full.tableId, toTable: empty.tableId });
  }

  state.sort((a, b) => a.tableId.localeCompare(b.tableId, undefined, { numeric: true }));
  return { tables: state, moves };
}
