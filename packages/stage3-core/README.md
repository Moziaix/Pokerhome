# @pokerhome/stage3-core – Stufe 3

Reine Spiellogik (TypeScript, ohne UI und Netzwerk) für **Turniere, Omaha, Saison-Ligen und Quiz**.
Läuft im Colyseus-Spielserver (Stufe 2) und kann für die Flutter-App über eine Edge Function
oder als Dart-Port genutzt werden.

```bash
npm install
npm test        # 42 Tests
npm run build
```

## Module

| Modul | Inhalt |
|---|---|
| `omaha/` | Kartenformat (`"As"`, `"Td"`), 5-Karten-Bewerter-Schnittstelle, beste Omaha-Hand (genau 2 Hand- + 3 Boardkarten, PLO4/PLO5), Gewinner/Split, Pot-Limit-Maximum |
| `tournament/` | Blind-Struktur-Generator (Turbo/Normal/Deep, Antes, Pausen), aktuelles Level nach Zeit, Auszahlungstabelle (Spielgeld), Sitzplatzvergabe, Tisch-Ausgleich/-Zusammenlegung, Turnierzustand (Anmeldung, Rebuys, Platzvergabe, gleichzeitiges Ausscheiden) |
| `league/` | Saison-Ligen: Punkteformeln (F1, linear, √-Formel), Best-of-N, Knockout-/Teilnahmepunkte, Gleichstände, Tabelle mit Tiebreaks, Saison-Auszeichnungen |
| `quiz/` | 31 feste Fragen auf Deutsch (Regeln, Handränge, Wahrscheinlichkeit, Strategie, Omaha, Turnier, Etikette), generierte Fragen ("Wer gewinnt?", Pot Odds, Omaha-Hand benennen), Quiz-Runde mit Punkten/Serie/Zeitbonus, Lernfortschritt per Leitner-Boxen |

## Wo das benutzt wird

- **Handbewertung** kommt ausschließlich aus der Engine (`packages/poker-engine`: `evaluate5`, `evaluateOmaha`).
  Omaha am Tisch (4/5 Karten, Pot-Limit) ist direkt in der Engine eingebaut (`variant` in `PokerTable`).
- **Turniere:** `server/src/TournamentRoom.ts` nutzt `generateBlindStructure`, `Tournament` und die Auszahlungstabelle.
- **Ligen:** Die App rechnet nicht selbst; die Tabelle kommt aus der Datenbank-Funktion `league_standings`
  (gleiche Regeln wie `league/`, Migration `supabase/migrations/20261216150000_stufe3_turniere_ligen_quiz.sql`).
- **Quiz:** Die App hat eine Dart-Fassung (`app/lib/features/quiz`) mit denselben Fragen-IDs.
- **Sprachchat:** Token-Ausgabe im Spielserver (`server/src/voice.ts`), App in `app/lib/features/voice`.
