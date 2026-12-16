import '../domain/lesson.dart';

/// Die ersten zehn Lektionen. Inhalte liegen in der App, nur der
/// Fortschritt wird in Supabase gespeichert.
const lessons = <Lesson>[
  Lesson(
    id: 'handrangfolge',
    title: 'Die Handrangfolge',
    summary:
        'Welche Hand schlägt welche – von der Royal Flush bis zur High Card.',
    minutes: 4,
    level: 'Einsteiger',
    sections: [
      LessonSection('Die zehn Hände, von stark nach schwach', '''
• Royal Flush: A K Q J 10 in einer Farbe
• Straight Flush: fünf aufeinanderfolgende Karten in einer Farbe, z. B. 5 6 7 8 9 ♥
• Vierling (Quads): vier gleiche Werte, z. B. K K K K
• Full House: Drilling plus Paar, z. B. 8 8 8 + 3 3
• Flush: fünf Karten einer Farbe
• Straße: fünf aufeinanderfolgende Werte in beliebigen Farben
• Drilling: drei gleiche Werte
• Zwei Paare
• Ein Paar
• High Card: nichts davon, es zählt die höchste Karte'''),
      LessonSection(
        'Immer die besten fünf Karten',
        '''
Bei Texas Hold'em hast du zwei eigene Karten und fünf Gemeinschaftskarten. Deine Hand besteht immer aus den besten fünf der sieben Karten. Du darfst beide, eine oder keine deiner eigenen Karten verwenden.

Liegt auf dem Board selbst die beste Hand (z. B. eine Straße) und niemand hat etwas Besseres, wird der Pot geteilt.''',
      ),
      LessonSection('Kicker und Sonderfälle', '''
Haben zwei Spieler dasselbe Paar, entscheidet die höchste Beikarte, der Kicker. A-K schlägt A-Q auf einem Board mit Ass.

Das Ass ist hoch und niedrig: A 2 3 4 5 ist die kleinste Straße („Wheel“). Eine Straße „um die Ecke“ (Q K A 2 3) gibt es nicht.

Farben haben keinen Rang. Herz ist nicht besser als Pik.'''),
    ],
    takeaways: [
      'Flush schlägt Straße, Full House schlägt Flush.',
      'Es zählen immer die besten fünf aus sieben Karten.',
      'Bei gleicher Hand entscheidet der Kicker, sonst wird geteilt.',
    ],
  ),
  Lesson(
    id: 'ablauf-einer-hand',
    title: 'Ablauf einer Hand',
    summary: 'Blinds, Preflop, Flop, Turn, River und Showdown einfach erklärt.',
    minutes: 5,
    level: 'Einsteiger',
    sections: [
      LessonSection(
        'Blinds und Dealer-Button',
        '''
Der Button markiert den Geber. Links davon setzen Small Blind und Big Blind Pflichteinsätze, damit es in jeder Hand etwas zu gewinnen gibt. Der Button wandert nach jeder Hand einen Platz weiter.''',
      ),
      LessonSection('Die vier Setzrunden', '''
• Preflop: Jeder bekommt zwei Karten. Der Spieler links vom Big Blind beginnt.
• Flop: Drei Gemeinschaftskarten. Ab jetzt beginnt der erste aktive Spieler links vom Button.
• Turn: Die vierte Karte.
• River: Die fünfte Karte, danach letzte Setzrunde.'''),
      LessonSection(
        'Deine Optionen',
        '''
• Check: schieben, wenn noch niemand gesetzt hat
• Bet: als Erster setzen
• Call: mitgehen
• Raise: erhöhen
• Fold: aussteigen

Ein Raise muss mindestens so groß sein wie der vorige Einsatz oder die vorige Erhöhung.''',
      ),
      LessonSection(
        'Showdown',
        '''
Sind nach dem River noch mindestens zwei Spieler dabei, werden die Karten gezeigt. Wer zuletzt gesetzt oder erhöht hat, zeigt zuerst. Die beste Hand gewinnt den Pot.''',
      ),
    ],
    takeaways: [
      'Preflop beginnt links vom Big Blind, danach links vom Button.',
      'Ein Raise ist mindestens so groß wie die vorige Erhöhung.',
      'Wer zuletzt aggressiv war, zeigt im Showdown zuerst.',
    ],
  ),
  Lesson(
    id: 'position',
    title: 'Position: Warum der Button König ist',
    summary:
        'Wer später handelt, weiß mehr. Das ist der größte Vorteil am Tisch.',
    minutes: 5,
    level: 'Einsteiger',
    sections: [
      LessonSection('Früh, mittel, spät', '''
• Frühe Position: die ersten Spieler nach dem Big Blind (Under the Gun)
• Mittlere Position: die Plätze danach
• Späte Position: Cutoff (rechts vom Button) und Button
• Blinds: Preflop handeln sie zuletzt, nach dem Flop aber zuerst'''),
      LessonSection(
        'Warum Position so viel wert ist',
        '''
Wer zuletzt handelt, sieht zuerst, was alle anderen tun. Du kannst günstig eine Karte mitnehmen, wenn alle checken, den Pot klein halten oder einen schwachen Check sofort angreifen.

Aus früher Position musst du dagegen ohne Information entscheiden und wirst nach dir noch von vielen Spielern „bedroht“.''',
      ),
      LessonSection(
        'Was das für dich heißt',
        '''
Spiele aus früher Position nur starke Hände. Je näher du am Button sitzt, desto mehr Hände kannst du eröffnen. Aus den Blinds sei vorsichtig: Du spielst die ganze Hand ohne Position.''',
      ),
    ],
    takeaways: [
      'Je später du dran bist, desto mehr Hände kannst du spielen.',
      'Aus früher Position nur starke Hände eröffnen.',
      'Die Blinds sind nach dem Flop die schlechtesten Plätze.',
    ],
  ),
  Lesson(
    id: 'starthaende',
    title: 'Starthände: Was spielen?',
    summary:
        'Eine einfache Tabelle für die ersten Abende – ohne Auswendiglernen.',
    minutes: 6,
    level: 'Einsteiger',
    sections: [
      LessonSection('Die Faustregel', '''
Die meisten Hobbyspieler spielen zu viele Hände. Mit nur 20–25 % der Hände bist du in einer typischen Freundesrunde schon klar im Vorteil.

„s“ heißt suited (gleiche Farbe), „o“ offsuit (verschiedene Farben).'''),
      LessonSection('Frühe Position (als Erster eröffnen)', '''
• Paare: 77 und höher
• Asse: AK, AQ, AJs, ATs
• Sonst: KQs'''),
      LessonSection('Mittlere Position', '''
Zusätzlich:
• Paare: 55, 66
• AJo, A9s–A8s
• KQo, KJs, QJs, JTs'''),
      LessonSection('Cutoff und Button', '''
Zusätzlich:
• alle Paare
• alle suited Asse (A2s–A9s)
• KT+, QT+, J9s+, T9s, 98s, 87s
• A-x offsuit ab ATo'''),
      LessonSection(
        'Warum suited und verbunden?',
        '''
Gleichfarbige und aufeinanderfolgende Karten können Flushs und Straßen bilden und gewinnen dann große Pots. Hände wie K7o oder Q5o treffen dagegen oft ein Paar mit schlechtem Kicker – und verlieren damit Geld.''',
      ),
    ],
    takeaways: [
      'Weniger Hände spielen ist der schnellste Weg zu besseren Ergebnissen.',
      'Aus früher Position eng, am Button deutlich lockerer.',
      'Suited und verbundene Karten sind mehr wert als lose Bilder.',
    ],
  ),
  Lesson(
    id: 'raise-statt-limp',
    title: 'Raise statt Limp',
    summary: 'Warum du lieber erhöhst als nur den Big Blind mitzugehen.',
    minutes: 4,
    level: 'Einsteiger',
    sections: [
      LessonSection(
        'Was ist Limpen?',
        '''
Limpen heißt, preflop nur den Big Blind mitzugehen. Das wirkt vorsichtig, ist aber meist ein Fehler: Du lädst alle zum billigen Mitspielen ein und kannst den Pot kaum noch vor dem Flop gewinnen.''',
      ),
      LessonSection(
        'Wie hoch erhöhen?',
        '''
• Als Erster: 2,5–3 Big Blinds
• Für jeden Limper vor dir: plus 1 Big Blind
• In sehr lockeren Freundesrunden, wo immer fünf Leute mitgehen: ruhig 4–5 Big Blinds

Erhöhe mit starken und schwachen Händen gleich hoch, sonst verrätst du deine Karten.''',
      ),
      LessonSection(
        'Die Vorteile',
        '''
Du gewinnst manchmal sofort die Blinds, spielst gegen weniger Gegner und hast nach dem Flop die Initiative. Gegner erwarten dann eine starke Hand – das macht spätere Einsätze glaubwürdiger.''',
      ),
    ],
    takeaways: [
      'Eröffne mit einem Raise, nicht mit einem Call.',
      '2,5–3 Big Blinds plus 1 pro Limper.',
      'Gleiche Größe für starke und schwächere Hände.',
    ],
  ),
  Lesson(
    id: 'pot-odds',
    title: 'Pot Odds ohne Mathe-Studium',
    summary: 'Outs zählen, die 2-und-4-Regel und wann sich ein Call lohnt.',
    minutes: 6,
    level: 'Fortgeschritten',
    sections: [
      LessonSection('Outs zählen', '''
Outs sind die Karten, die deine Hand vermutlich zur besten machen.
• Flush-Draw (vier einer Farbe): 9 Outs
• Offene Straße (z. B. 7-8 auf 6-9-K): 8 Outs
• Gutshot (eine Lücke in der Straße): 4 Outs
• Zwei Overcards: etwa 6 Outs'''),
      LessonSection('Die 2-und-4-Regel', '''
• Am Flop mit zwei Karten noch zu kommen (wenn du bis zum River siehst): Outs × 4
• Nur noch eine Karte: Outs × 2

Flush-Draw am Turn: 9 × 2 = rund 18 % Chance, am River zu treffen.'''),
      LessonSection(
        'Lohnt sich der Call?',
        '''
Vergleiche deine Trefferchance mit dem Preis:
Benötigte Chance = Call ÷ (Pot + Einsatz des Gegners + dein Call)

Beispiel: Pot 60 €, Gegner setzt 20 €, du musst 20 € zahlen. 20 ÷ (60 + 20 + 20) = 20 %. Mit einem Flush-Draw am Turn (etwa 18–20 %) ist das knapp zu teuer – außer du gewinnst bei Treffer noch weiteres Geld („implizite Odds“).''',
      ),
    ],
    takeaways: [
      'Outs × 4 am Flop, Outs × 2 am Turn.',
      'Call lohnt sich, wenn die Trefferchance größer als der Preisanteil ist.',
      'Implizite Odds: Was du nach dem Treffer noch gewinnst, zählt mit.',
    ],
  ),
  Lesson(
    id: 'continuation-bet',
    title: 'Die Continuation Bet',
    summary: 'Nach dem eigenen Preflop-Raise am Flop weitersetzen – wann und wie viel.',
    minutes: 5,
    level: 'Fortgeschritten',
    sections: [
      LessonSection(
        'Was ist eine C-Bet?',
        '''
Wer preflop erhöht hat und am Flop wieder setzt, macht eine Continuation Bet. Weil du preflop Stärke gezeigt hast, glauben dir die Gegner oft – auch wenn du nichts getroffen hast.''',
      ),
      LessonSection(
        'Gute Flops für eine C-Bet',
        '''
• Trockene Boards mit hohen Karten, z. B. K-7-2 verschiedenfarbig
• Gegen nur einen Gegner
• Wenn du Position hast

Vorsichtiger: auf nassen, verbundenen Boards wie 8-9-T mit zwei Herz und gegen drei oder mehr Gegner. Da hat oft jemand etwas getroffen.''',
      ),
      LessonSection(
        'Wie viel?',
        '''
Auf trockenen Boards reicht ein Drittel des Pots. Auf nassen Boards, wenn du wirklich etwas hast, eher zwei Drittel, damit Draws nicht billig mitgehen.''',
      ),
    ],
    takeaways: [
      'C-Bets funktionieren am besten gegen einen Gegner auf trockenen Boards.',
      'Gegen viele Gegner nur mit echter Hand weitersetzen.',
      '1/3 Pot auf trockenen, 2/3 Pot auf nassen Boards.',
    ],
  ),
  Lesson(
    id: 'bluffen',
    title: 'Bluffen mit Plan',
    summary: 'Gute Bluffs erzählen eine glaubwürdige Geschichte – und haben einen Plan B.',
    minutes: 5,
    level: 'Fortgeschritten',
    sections: [
      LessonSection(
        'Semi-Bluffs zuerst',
        '''
Der beste Bluff ist einer, der noch gewinnen kann: Mit einem Flush- oder Straßen-Draw zu setzen heißt, du gewinnst, wenn der Gegner aufgibt, oder wenn deine Karte kommt.''',
      ),
      LessonSection('Wann ein Bluff Sinn ergibt', '''
• Wenige Gegner – am besten genau einer
• Deine Geschichte passt: Du hast preflop erhöht und jetzt fällt ein Ass
• Der Gegner kann überhaupt folden (siehe nächste Lektion)
• Das Board macht deine behauptete Hand wahrscheinlich'''),
      LessonSection(
        'Wann lieber nicht',
        '''
Gegen Spieler, die „nur mal schauen wollen“, und in Pots mit vier Leuten ist Bluffen teuer. In vielen Freundesrunden ist das häufiger der Fall, als man denkt.''',
      ),
    ],
    takeaways: [
      'Lieber mit Draws bluffen als mit gar nichts.',
      'Bluffs gegen einen Gegner, nicht gegen den ganzen Tisch.',
      'Deine Einsätze müssen zur Geschichte der Hand passen.',
    ],
  ),
  Lesson(
    id: 'freundesrunde-lesen',
    title: 'Die Freundesrunde lesen',
    summary:
        'Typische Spielertypen in Heimrunden und wie du gegen sie spielst.',
    minutes: 5,
    level: 'Fortgeschritten',
    sections: [
      LessonSection(
        'Die Calling Station',
        '''
Geht fast immer mit, foldet ungern. Gegen sie: nie bluffen, aber mit guten Händen groß setzen. Sie bezahlt dich.''',
      ),
      LessonSection(
        'Der Fels',
        '''
Spielt kaum Hände, setzt nur mit Monstern. Gegen ihn: Seine Blinds kannst du oft stehlen. Wenn er plötzlich groß setzt, glaub es ihm und steig mit mittelstarken Händen aus.''',
      ),
      LessonSection(
        'Der Maniac',
        '''
Erhöht ständig, blufft viel. Gegen ihn: mit guten Händen einfach mitgehen und ihn weiterbluffen lassen, statt selbst zu erhöhen. Geduld zahlt sich aus.''',
      ),
      LessonSection(
        'Achte auf Muster',
        '''
Wer zeigt seine Karten nach einem Bluff stolz her? Wer setzt immer gleich viel? Wer wird nach einem verlorenen großen Pot hektisch? Die Statistik in der App hilft dir, das über mehrere Abende zu sehen.''',
      ),
    ],
    takeaways: [
      'Gegen Leute, die immer callen: nicht bluffen, Value setzen.',
      'Gegen enge Spieler: Blinds stehlen, bei Gegenwehr aussteigen.',
      'Gegen Dauer-Erhöher: Gute Hände langsam spielen.',
    ],
  ),
  Lesson(
    id: 'tilt-und-budget',
    title: 'Tilt und Budget',
    summary: 'Ruhig bleiben, Limits setzen und den Abend genießen.',
    minutes: 4,
    level: 'Einsteiger',
    sections: [
      LessonSection(
        'Was ist Tilt?',
        '''
Nach einem Bad Beat oder einer Pechsträhne spielen viele zu viele Hände, bluffen aus Frust oder kaufen sofort nach. Das kostet mehr als jede falsche Entscheidung am Flop.''',
      ),
      LessonSection('Was hilft', '''
• Vor dem Abend festlegen, wie viele Rebuys du höchstens machst
• Nach einem großen verlorenen Pot eine Runde aussetzen oder etwas trinken gehen (Wasser!)
• Ergebnisse über viele Abende ansehen, nicht über eine Hand'''),
      LessonSection(
        'Pokern bleibt Unterhaltung',
        '''
Spiele nur mit Geld, dessen Verlust dir nichts ausmacht. Wenn Poker sich nicht mehr nach Spaß anfühlt, ist eine Pause die beste Entscheidung. Hilfe und Beratung gibt es anonym und kostenlos, z. B. bei der Spielsuchthilfe in Österreich oder über check-dein-spiel.de in Deutschland.''',
      ),
    ],
    takeaways: [
      'Rebuy-Limit vor dem Abend festlegen.',
      'Nach einem Bad Beat kurz Pause machen.',
      'Nur mit Geld spielen, dessen Verlust dir nichts ausmacht.',
    ],
  ),
];

Lesson? lessonById(String id) {
  for (final l in lessons) {
    if (l.id == id) return l;
  }
  return null;
}
