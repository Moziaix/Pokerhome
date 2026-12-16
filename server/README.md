# Pokerhome Spielserver (Stufe 2: Online-Tisch mit Spielgeld)

Colyseus-Server für Texas Hold'em mit **Spielgeld**. Die Regeln stecken in
[`packages/poker-engine`](../packages/poker-engine), der Server kümmert sich um
Verbindungen, Zug-Timer, private Handkarten und das Speichern des Handverlaufs in Supabase.

> Grundregel: Online-Spielgeld hat **keine** Verbindung zum Home-Game-Zähler / zur Schulden-Abrechnung.

## Starten

```bash
cd packages/poker-engine && npm install && npm run build
cd ../../server && npm install
cp .env.example .env        # Supabase-Werte eintragen oder ALLOW_GUESTS=1 zum Ausprobieren
npm run dev                 # ws://localhost:2567
npm test                    # Server-Tests
```

Datenbank: Migration [`supabase/migrations/20261216130000_stufe2_online_hands.sql`](../supabase/migrations/20261216130000_stufe2_online_hands.sql) einspielen (`supabase db push`); setzt das Stufe-1-Schema voraus. SQL-Test: `supabase/tests/stufe2_test.sql`.

## Protokoll für die App

Raumname: **`holdem`**. Die App verbindet sich mit dem Supabase-Zugriffstoken des Nutzers
(`client.auth.token = session.accessToken`). Mit `groupId` dürfen nur Mitglieder dieser Gruppe an den Tisch;
pro Gruppe wird ein passender Tisch gefunden oder erstellt (`filterBy: groupId`).

```ts
const room = await client.joinOrCreate("holdem", {
  groupId,            // optional, Gruppe aus Stufe 1
  smallBlind: 5, bigBlind: 10, ante: 0,
  startingStack: 1000,   // Spielgeld pro Platz
  maxSeats: 6, turnSeconds: 30,
  seat: 2,            // optional: Wunschplatz
});
```

### Öffentlicher Zustand (`room.state`)

`street` (idle/preflop/flop/turn/river/showdown), `board`, `pot`, `currentBet`, `buttonSeat`, `toActSeat`,
`turnDeadline` (ms), `smallBlind`/`bigBlind`/`ante`, `handNumber`, `lastHandSummary`,
`players` (Map nach playerId: `name, seat, stack, bet, inHand, folded, allIn, sittingOut, connected, lastAction, shownCards`).
Handkarten sind **nie** im öffentlichen Zustand.

### Nachrichten App → Server

| Typ | Inhalt | Bedeutung |
|---|---|---|
| `action` | `{ type: "fold"\|"check"\|"call"\|"bet"\|"raise"\|"allin", amount? }` | `amount` = Gesamteinsatz in dieser Setzrunde („erhöhen auf“) |
| `sitOut` / `sitIn` | – | Pause / zurück |
| `rebuy` | – | Spielgeld wieder auf Start-Stack auffüllen (zwischen Händen) |
| `history` | `{ limit? }` | letzte Hände dieses Tisches |
| `stats` | – | Statistik dieses Tisches seit Start |

### Nachrichten Server → App

| Typ | Inhalt |
|---|---|
| `holeCards` | `["As","Kd"]` – nur an den eigenen Spieler |
| `yourTurn` | `{ canCheck, callAmount, isBet, canRaise, minRaiseTo, maxRaiseTo }` |
| `action` | `{ seat, playerId, action, amount, betTo, street }` |
| `showdown` | `[{ playerId, holeCards, handName, bestCards }]` |
| `potAwarded` | `{ amount, winners: [{ playerId, amount }] }` |
| `handEnded` | Handverlauf (fremde, nicht gezeigte Karten entfernt) |
| `busted` | `{ canRebuy, amount }` |
| `history` / `stats` | Antworten auf die Anfragen oben |
| `error` | `{ message }` (deutsch, z. B. „Du bist nicht am Zug“) |

### Verhalten

- Nächste Hand startet automatisch 4 s nach der letzten, sobald 2 Spieler mit Chips sitzen.
- Zug-Timer: nach `turnSeconds` wird automatisch gecheckt oder gefoldet; nach 2 Zeitüberschreitungen in Folge Pause.
- Verbindungsabbruch: 60 s für Reconnect, danach verlässt der Spieler den Tisch.
- Wer geht und wiederkommt, bekommt seinen alten Stack zurück (kein Gratis-Nachfüllen).

## Online-Statistik und Handverlauf in Supabase

- `online_hands`: eine Zeile pro Hand, `history` als JSON (ohne verdeckte Karten)
- `online_hand_players`: pro Spieler und Hand Bilanz und Kennzahlen (VPIP, PFR, Showdown …)
- `online_hand_hole_cards`: eigene Handkarten, per RLS nur für den Besitzer lesbar
- View `online_player_stats`: Hände, Gewinnrate, VPIP %, PFR %, Showdowns, Spielgeld-Bilanz, größter Pot – pro Nutzer und Gruppe

Lesen nur für Teilnehmer der jeweiligen Hand (RLS). Geschrieben wird ausschließlich vom Server.
