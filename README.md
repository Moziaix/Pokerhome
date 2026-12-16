# PokerHome

Handy-Poker-App für Freundesrunden – **ohne Echtgeld**.
Home-Game-Zähler mit Abrechnung, Blind-Timer, Statistik und Lektionen (Stufe 1),
später ein privater Online-Tisch mit Spielgeld (Stufe 2) und Turniere/Ligen (Stufe 3).

| Ordner | Inhalt |
|---|---|
| `app/` | Flutter-App (iOS, Android, Web) |
| `supabase/` | Datenbank-Schema (Migrationen), SQL-Tests, CLI-Konfiguration |
| `server/` | Colyseus-Spielserver für den Online-Tisch (Stufe 2) |
| `docs/` | Architektur und Konventionen |

Architektur, Ordner-Regeln und Zuständigkeiten: [docs/ARCHITEKTUR.md](docs/ARCHITEKTUR.md).

## Schnellstart

1. **Supabase-Projekt** anlegen (Region EU, z. B. Frankfurt) und die Migrationen aus
   `supabase/migrations/` einspielen – entweder per `supabase db push` (CLI) oder im
   SQL-Editor des Dashboards der Reihe nach ausführen.
2. Unter *Authentication → Providers → Email* für den Start „Confirm email“ ausschalten
   (sonst muss jeder zuerst seine E-Mail bestätigen).
3. In `app/` die Datei `env.example.json` nach `env.json` kopieren und URL + Publishable Key
   aus *Project Settings → API Keys* eintragen.
4. App starten:
   ```bash
   cd app
   flutter pub get
   flutter run --dart-define-from-file=env.json
   ```

## Tests

```bash
cd app && flutter analyze && flutter test   # App
supabase/tests/run_local.sh                 # Schema + Rechte (braucht lokales Postgres)
```

> Die App wickelt kein Geld ab und veranstaltet kein Glücksspiel.
> Private Spielrunden liegen in der Verantwortung der Teilnehmer.
