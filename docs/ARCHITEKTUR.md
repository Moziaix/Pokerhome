# Architektur & Konventionen

Drei Ausbaustufen werden parallel gebaut. Diese Datei legt fest, wer was besitzt,
damit sich die Stufen nicht in die Quere kommen.

## Grundregel (rechtlich, nicht verhandelbar)

**Online-Spielgeld (Stufe 2/3) wird nie mit dem Schulden-Zähler verbunden.**
Keine Tabelle, View oder Funktion aus dem Online-Bereich darf `settlements`,
`game_sessions`, `session_players` oder `session_buy_ins` lesen oder schreiben,
und umgekehrt. Keine Zahlungen in der App, kein Chip-Verkauf, nichts auszahlen.

## Stack

- **App:** Flutter (Dart 3), Riverpod für State, go_router für Navigation,
  `supabase_flutter` für Login und Daten. Material kommt aus `package:material_ui`.
- **Backend:** Supabase (Postgres + Auth + Realtime), Region EU.
- **Online-Tisch (Stufe 2):** Node.js + Colyseus in `server/`. Der Server mischt und
  entscheidet alles; die App zeigt nur an. Der Server prüft das Supabase-JWT des Nutzers.

## Ordner im Repo

| Ordner | Stufe | Inhalt |
|---|---|---|
| `app/` | alle | Flutter-App |
| `supabase/` | alle | Migrationen, SQL-Tests |
| `packages/poker-engine/` | 2 | Spiellogik Hold'em (TypeScript) |
| `server/` | 2 | Colyseus-Spielserver |
| `packages/stage3-core/` | 3 | Turnier-, Omaha-, Liga-, Quiz-Logik (TypeScript) |

SQL-Entwürfe aus `packages/*/sql/` gehören als Migration nach `supabase/migrations/`,
sobald sie fertig sind, damit es nur einen Schema-Stand gibt.

## Ordner in `app/lib/`

```
core/            Konfiguration, Supabase-Client, Router, Theme, Geld-Formatierung
features/
  auth/          Login/Registrierung                       (Stufe 1)
  shell/         Untere Navigation; tabs.dart = Liste der Tabs
  groups/        Freundesgruppen, Mitglieder, Einladungscode (Stufe 1)
  home_game/     Abende, Buy-ins, Abrechnung wer-zahlt-wem (Stufe 1)
  blind_timer/   Blind-Timer und Strukturen                 (Stufe 1, Stufe 3 nutzt mit)
  stats/         Live-Statistik                             (Stufe 1)
  lessons/       Lektionen                                  (Stufe 1, Quiz: Stufe 3)
  profile/       Profil, Abmelden                           (Stufe 1)
  online_table/  Online-Tisch, Handverlauf, Online-Statistik (Stufe 2)
  tournaments/   Sit & Go: Lobby-Optionen, Turnier-Kopfzeile, Endstand  (Stufe 3)
  omaha/         Spielvarianten (Hold'em, Omaha, Omaha 5)               (Stufe 3)
  voice/         Sprachchat am Tisch (LiveKit), Token vom Spielserver  (Stufe 3)
  quiz/          Poker-Quiz im Tab „Lernen“                            (Stufe 3)
  leagues/       Saison-Ligen im Tab „Liga“ einer Runde                (Stufe 3)
```

Jedes Feature hat intern `domain/` (reine Dart-Logik, ohne Flutter, gut testbar),
`data/` (Repositories gegen Supabase) und `ui/` (Screens/Widgets).
Unterseiten eines Tabs stehen in `features/<x>/routes.dart`.

**Neuer Tab:** einen Eintrag in `features/shell/tabs.dart` ergänzen (Stufe 2: „Online“).
Sonst sollten Stufen 2 und 3 nur in ihren eigenen Feature-Ordnern arbeiten.
Änderungen an `core/` bitte klein halten und im PR erwähnen.

## Datenbank

- Migrationen in `supabase/migrations/`, Dateiname `YYYYMMDDHHMMSS_<stufe>_<thema>.sql`,
  z. B. `20261220000000_stufe2_online_tables.sql`. Bestehende Migrationen nie ändern,
  immer eine neue anlegen.
- Tabellen-Präfixe: Stufe 2 `online_*` (z. B. `online_tables`, `online_hands`),
  Stufe 3 `tournament_*`, `league_*`, `quiz_*`.
- Geld/Chips immer als `bigint` in ganzen Einheiten (`*_cents` für Euro im Zähler,
  `*_chips` für Spielgeld) – nie Gleitkommazahlen.
- RLS ist auf jeder Tabelle Pflicht. Hilfsfunktionen: `public.is_group_member(group_id)`,
  `public.is_group_admin(group_id)`.
- SQL-Tests in `supabase/tests/*_test.sql`, laufen mit `supabase/tests/run_local.sh`.

### Stufe-1-Schema (Kurzüberblick)

| Tabelle | Zweck |
|---|---|
| `profiles` | 1:1 zu `auth.users`, wird per Trigger beim Registrieren angelegt |
| `groups` | Freundesgruppe mit `invite_code` |
| `group_members` | Mitglied: App-Nutzer (`user_id`) oder Gast ohne Konto (`user_id` null) |
| `game_sessions` | ein Live-Abend, Status `running`/`finished` |
| `session_players` | Spieler am Abend mit Endstand `cash_out_cents` |
| `session_buy_ins` | Buy-in / Rebuy / Add-on |
| `settlements` | Überweisung „A zahlt B x €“, abhakbar (`paid_at`) |
| `blind_structures` | gespeicherte Blind-Strukturen einer Gruppe |
| `lesson_progress` | erledigte Lektionen pro Nutzer |
| View `session_results` | Gewinn/Verlust pro Spieler und abgeschlossenem Abend |

RPCs: `create_group`, `join_group_by_code`, `claim_guest_member`, `finish_session`.

Stufe 2 kann Freundesgruppen wiederverwenden (z. B. `online_tables.group_id`),
aber nur zum Einladen – nie für Geld.

## Git

- `main` ist der Integrations-Branch. Jede Stufe arbeitet auf eigenem Branch und öffnet PRs gegen `main`.
- CI (`.github/workflows/ci.yml`) muss grün sein: `flutter analyze`, `flutter test`, SQL-Tests.
