# @pokerhome/poker-engine

Reine TypeScript-Regel-Engine für Texas Hold'em (No-Limit) und Omaha (Pot-Limit, 4 oder 5 Karten; `new PokerTable({ variant: "omaha" })`), Spielgeld, ohne Netzwerk-Abhängigkeiten. Omaha-Bewertung: `evaluateOmaha(hole, board)` (genau 2 Hand- + 3 Boardkarten).

- `evaluate5(cards)` / `evaluateBest(cards)`: Handbewertung, Karten als `"As"`, `"Td"`, `"2c"`; höherer Wert = bessere Hand
- `PokerTable`: Zustandsautomat für einen Tisch (2–10 Plätze): Blinds, Ante, Button, Setzrunden,
  Mindest-Raise, unvollständige All-in-Erhöhungen, Side-Pots, Split-Pots (Rest-Chip links vom Button),
  nicht gecallte Einsätze, Verlassen während der Hand, `setBlinds()` ab nächster Hand, Ereignis `playerBusted`
- `HandHistory`, `redactHistory()`, `summarizeHistory()`: Handverlauf
- `computeStats()`, `leaderboard()`: Statistik (VPIP, PFR, Gewinnrate, Showdowns, Bilanz)

```bash
npm install
npm test        # Vitest, inkl. Fuzz-Test über ~1.000 Zufallshände
npm run build
```

Bekannte Vereinfachung: Mehrere unvollständige All-in-Erhöhungen, die zusammen eine volle Erhöhung
ergeben, öffnen die Action nicht wieder.
