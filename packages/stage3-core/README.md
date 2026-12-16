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
| `sql/0300_stage3.sql` | Vorschlag für Supabase-Tabellen + RLS (wird beim Zusammenführen an Stufe 1 angepasst) |

## Abstimmung mit Stufe 2 (Engine)

- Engine: `packages/poker-engine/` (`@pokerhome/poker-engine`), exportiert `evaluate5(cards: string[]): number`.
  Beim Zusammenführen: `setFiveCardEvaluator(engine.evaluate5)` aufrufen. Bis dahin nutzt Omaha den
  eigenen Ersatz-Bewerter (`fallbackEvaluate5`, gegen alle 2.598.960 Hände geprüft).
- Tisch: `setBlinds({ smallBlind, bigBlind, ante })` ab nächster Hand ← `Tournament.currentLevel()`;
  Ereignis `playerBusted { playerId, seat }` → `Tournament.onPlayerBusted()`.
- Omaha am Tisch braucht in der Engine: 4/5 Hole Cards austeilen, Showdown über `bestOmahaHand`,
  Einsatzlimit über `potLimitMaxRaiseTo`. Setzrunden, Side Pots usw. bleiben in der Engine.

## Sprachchat (Konzept, noch nicht gebaut)

Empfehlung: **LiveKit** (Open Source, WebRTC, offizielles Flutter-SDK `livekit_client`, Cloud-Gratisstufe
oder selbst hostbar). Ablauf:
1. Ein Tisch/Turniertisch = ein LiveKit-Raum (`table:<id>`).
2. Supabase Edge Function `voice-token` prüft per RLS, dass der Nutzer am Tisch sitzt bzw. in der Gruppe ist,
   und stellt ein kurzlebiges LiveKit-Token aus (Schlüssel nur serverseitig).
3. In der App: Push-to-Talk standardmäßig, Stummschalten pro Spieler, Sprechanzeige am Sitzplatz.
4. Keine Aufzeichnung. Für Jugendschutz/Meldungen: Melden-Knopf + Spieler stummschalten.

Wird gebaut, sobald Online-Tisch (Stufe 2) und App-Grundgerüst (Stufe 1) stehen.
