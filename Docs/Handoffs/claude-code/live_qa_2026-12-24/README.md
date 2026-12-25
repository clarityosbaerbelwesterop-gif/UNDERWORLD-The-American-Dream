# Live-Spieltest auf dem Pod – Abschlussbericht (T-BUILD-07, 24.12.2026)

**Kurzfassung.** Der Stand, den Bärbel gespielt hat (Spiel-Build `307f53d5`, Quelle `b2eaa57c`), wurde auf ihrem Pod mit einer
echten RTX 4090 von fünf Opus-5.6-Spielern nacheinander gespielt: nur mit normalen Gamepad-Eingaben über den Browser-Stream.
Ihr Urteil stimmt: Der Kern trägt nicht. Gefunden wurden **58 Fehler** – 4 Blocker, 35 schwere,
15 leichte, 4 kosmetische – und 10 Dinge, die funktionieren. 2 Meldungen wurden zurückgezogen.
**Abgenommen ist noch kein einziger Fehler**; die Reparaturen laufen in eigenen Arbeitskopien und sind nicht zusammengeführt.

## Was gespielt wurde

- **Stand:** Spiel-Build `307f53d5`, Quelle `b2eaa57c`, unverändert. Nativer Linux-Build auf dem Pod, Bild und Ton über den
  Browser-Stream, nur der Agenten-Zugang mit eigenem Spielstand.
- **Zeit:** 18:38 bis 20:52 MEZ, fünf Runden. Die ersten vier dauerten je rund 30 Minuten; nach jeder hat ein zweiter
  Agent die Ursachen im Quelltext genau dieses Stands gesucht (`analysis_turn1.md` bis `analysis_turn4.md`). Die fünfte Runde
  wurde nach 15 Minuten vom Nutzungslimit des Kontos abgebrochen und nicht mehr analysiert; die letzte halbe Stunde des Pods
  (bis 21:21 MEZ) blieb deshalb ungenutzt.
- **Eingaben:** nur Sticks, Tasten und Trigger eines Gamepads über den Stream. Keine Teleports, keine Eingriffe in
  Spielstände, kein Befehl auf dem Pod. Der Pod wurde nicht neu gestartet, nicht verlängert, nichts wurde dazugebucht.
- **Wie weit:** Arrival bestanden – zu Fuß, weil das Auto in drei von vier Fahrten lautlos kaputtging. The Route bis zur geladenen Kiste und 330 m Fahrt, dann Sackgasse (totes Auto, Kiste nicht abladbar). Dead Drop als Einzelmission: der Hinterhalt wurde sechsmal verloren. The Raid, New York und der Abspann wurden **nicht** erreicht.

## Grenzen dieses Tests

- Gespielt haben Agenten, kein Mensch. Sie sehen Standbilder (10 je Sekunde) und werten Clips aus; für Zeitmessungen zählen
  nur die Clips mit 60 Bildern je Sekunde. Ob sich etwas gut anfühlt, kann dieser Test nicht sagen – nur, was kaputt ist.
- Bis 19:35 MEZ kam das Bild zeitweise bis zu 10 Sekunden verspätet bei den Spielern an (Fehler in unserem Werkzeug, behoben).
  Eine Meldung wurde deshalb zurückgezogen (F-2-3).
- Ton wurde gemessen, nicht gehört.
- Die Runpod-Werkzeuge sind in dieser Sitzung nie angekommen. Es wurde nur über den Spiel-Link gespielt; auf dem Pod selbst
  wurde nichts ausgeführt (keine Tests, kein Modellieren dort).
- Geprüft wurde nur der alte Stand. Ob die Reparaturen das Bild auf einer echten Grafikkarte heilen, ist **nicht** geprüft:
  dafür braucht es einen neuen Build auf einer Grafikkarte.

## Die größten Probleme, in dieser Reihenfolge

1. **Autos.** Sie gehen durch kleine Berührungen lautlos kaputt (F-1-13, F-2-5, F-4-2). Ein Auto aus dem fließenden Verkehr
   gehorcht nicht und lässt Jason nicht mehr heraus (F-2-14, F-2-15).
2. **Missionen verlieren ihren Stand.** Beenden, Fehlschlag oder Tod löschen in Los Angeles die Mission oder werfen an den
   ersten Schritt zurück (F-1-7, F-2-16, F-4-5). Mit totem Auto ist The Route eine Sackgasse (F-4-3).
3. **Kamera.** Zu Fuß gerät sie in Jasons Kopf, im Auto in Lieferwagen, Läden und Häuser, in der Garage aus dem Gebäude
   (F-1-1, F-1-11, F-1-12, F-3-4, F-5-2, F-5-4).
4. **Verkehr.** Er verkeilt Kreuzungen, schiebt Jasons Auto weg und rammt geparkte Autos (F-3-8, F-3-3, F-2-8).
5. **Kampf und Polizei.** Jason stirbt in zwei Sekunden ohne jede Rückmeldung; ein Polizist erschießt ihn bei einem Stern
   (F-4-7, F-5-1, F-4-4).
6. **Inszenierung und Ton.** Passanten laufen durch Sams Auftakt, Schilder hängen neben Köpfen (F-1-3, F-1-4, F-2-7); Dead Drop
   ist bis zum Hinterhalt stumm (F-4-10); es wird schlagartig Nacht (F-1-6).

## Alle Funde

Jeder Fund ist **live reproduziert** (auf der echten Grafikkarte gesehen, mit Bild oder Clip belegt). Die Spalte „Ursache“ sagt, ob die Stelle im Quelltext genau dieses Stands gefunden wurde. **Vollständig abgenommen ist kein einziger Fund.**

| Nr. | Schwere | Was der Spieler sieht | Ursache | Reparatur |
|---|---|---|---|---|
| F-2-5 | Blocker | Arrival scheitert erneut einen Block vor dem Ziel mit „Sedan destroyed“ nach einer langsamen Berührung (3 von 4 Fahrten) | im Code belegt (Summe der Treffer nicht gemessen) | T-VEH-09, T-MIS-10 |
| F-2-15 | Blocker | Dieses Auto gehorcht nicht: Gas, Bremse, Lenkung und Aussteigen tun nichts – Jason ist gefangen | im Code belegt (die Fahrer-KI gibt die Steuerung nie ab) | T-VEH-10 |
| F-4-2 | Blocker | Das Auto mit der Kiste bleibt mitten in der Fahrt lautlos liegen: kein Rauch, keine Beule, keine Meldung | vermutet (Zustand des Autos im Bild nicht sichtbar) | T-VEH-09 |
| F-4-3 | Blocker | Die Kiste kommt nie wieder vom Auto herunter: The Route ist dann weder zu schaffen noch scheitert sie | im Code belegt | T-MIS-09 beendet die Sackgasse; Kiste abladen: zweite Welle |
| F-1-1 | schwer | Kamera fällt an einer Wand in Jasons Kopf; Jason verschwindet, bis zu 45 % des Bilds sind schwarz | im Code belegt | T-CAM-01 |
| F-1-3 | schwer | In Sams Auftakt läuft ein Passant zwischen Sam und Jason durch und bleibt in Sams Nahaufnahme stehen | im Code belegt | T-CINE-01: behoben und zusammengeführt (`29c9efe8`), Vorher/Nachher-Bild mit Software-Renderer; echte Grafikkarte offen |
| F-1-4 | schwer | Der Spruch eines Passanten ersetzt in der Zwischenszene Sams Untertitel | im Code belegt | zweite Welle (T-CINE-01); am aktuellen Stand großteils behoben |
| F-1-6 | schwer | Um 19:30 Uhr Spielzeit wird es in einer halben Sekunde tiefe Nacht, ohne Dämmerung (3 von 3 Abenden) | im Code belegt | zweite Welle (T-LOOK-15) |
| F-1-7 | schwer | Beenden und Fortsetzen mitten in Arrival: Mission weg, kein Ziel, Sam weg, Uhr zurückgestellt | im Code belegt | T-MIS-10 |
| F-1-8 | schwer | Ein Taxi im Gegenverkehr bleibt 35 Sekunden neben Jasons Auto stehen, obwohl seine Spur frei ist | vermutet | T-OW-23 |
| F-1-9 | schwer | Rückwärtsgang träge und ungenau, das Auto rollt lange nach | im Code belegt | T-VEH-08 |
| F-1-11 | schwer | Die Kamera hinter dem Auto fährt durch einen Lieferwagen: man sieht sein Inneres samt Fahrer | im Code belegt | T-CAM-01 |
| F-1-12 | schwer | Beim Zurücksetzen steht die Kamera in einem Laden und schaut von innen durch die Schaufenster | im Code belegt | T-CAM-01 |
| F-1-13 | schwer | „MISSION FAILED – Sedan destroyed“ aus dem Nichts nach kleinen Remplern, ohne Rauch, Beule oder Warnung | teils belegt (Schaden je Stoß belegt, das Wegschleudern vermutet) | T-VEH-09, T-MIS-10 |
| F-1-14 | schwer | Zu Fuß: ein vorbeifahrendes Auto fährt durch die Kamera, das Innere des Fahrers füllt das Bild | im Code belegt | T-CAM-01 |
| F-1-16 | schwer | Nach dem zweiten Fehlschlag ist Sam weg; das Gespräch läuft trotzdem, gezeigt wird Jasons Hinterkopf | vermutet | T-CINE-01: behoben und zusammengeführt (`29c9efe8`), nur ohne Bild geprüft |
| F-1-18 | schwer | Ein Streifenwagen drückt gegen Jasons Auto; 4 Sekunden Gas und Rückwärtsgang helfen nicht, kein Polizist steigt aus | im Code belegt | T-OW-25: behoben und zusammengeführt (`20437a9e`): 0 m statt 19 m geschoben, Polizist steigt nach 1 s aus |
| F-1-19 | schwer | Das Auto fährt ohne Eingabe eine Wagenlänge vorwärts auf den Gehweg | vermutet | T-VEH-09 |
| F-2-2 | schwer | Ein Auto im Gegenverkehr fährt in Jasons stehendes Auto und schiebt es weiter | vermutet | T-OW-23 |
| F-2-7 | schwer | In Sams Nahaufnahmen hängt das Schild eines Nebenjobs neben seinem Kopf; Jason wird von hinten gezeigt, ein Geländerrohr quer über dem Kopf; der Himmel springt mitten im Gespräch | teils belegt | T-CINE-01: Kamera, Bühne und Gesicht behoben (`29c9efe8`); der Himmelssprung im Gespräch bleibt offen |
| F-2-8 | schwer | Ein Auto rammt Sams geparktes Auto von hinten auf den Gehweg, bevor Jason es erreicht; fünf Passanten drängen sich an einer Ecke | vermutet | T-OW-23 |
| F-2-9 | schwer | Arrival lässt sich zu Fuß beenden; das Ende ist leer (kein Bild, kein Satz), der alte Zieltext bleibt stehen | im Code belegt | T-CINE-01: endet nur noch mit Sams Auto, zu Fuß zeigt das Ziel auf das Auto, Zieltext am Ende gelöscht (`29c9efe8`), nur ohne Bild geprüft; ein eigenes Schlussbild oder ein Satz fehlt noch (Geschichte, Entscheidung der Eigentümerin) |
| F-2-10 | schwer | The Route zeigt dauerhaft „[Y] Interact“, obwohl die Kiste 270 m entfernt ist; nichts sagt, dass ein Fahrzeug nötig ist | im Code belegt | T-MIS-09 |
| F-2-12 | schwer | Kiste aufheben: keine Bewegung, die Kiste springt zu Jason und schwebt an seiner Schulter, er steht in der Pistolenhaltung | im Code belegt | T-MIS-09 |
| F-2-13 | schwer | „Drive the stash…“ und „[Y] Get in“ ohne nutzbares Auto in Reichweite; die Kiste hat keine Markierung | im Code belegt | T-MIS-09 |
| F-2-14 | schwer | Y neben einem geparkten Auto setzt Jason sofort in ein Auto, das auf der Gegenspur vorbeifährt; ein Stern | im Code belegt | T-VEH-10 |
| F-2-16 | schwer | The Route verlassen und fortsetzen: Mission, Ziel, Kiste und Auto sind weg | im Code belegt | T-MIS-10 |
| F-3-3 | schwer | Ein Auto im Gegenverkehr fährt Nase an Nase in Jasons Auto und schiebt es trotz Vollgas 8–10 m zurück | im Code belegt (die Fahrer-KI sieht erst ab 2,6 m vor der Wagenmitte, die Stoßstange sitzt bei 2,46 m) | T-OW-23 |
| F-3-4 | schwer | Beim Zurücksetzen steht die Kamera in einem leeren Haus | im Code belegt | T-CAM-01 |
| F-3-5 | schwer | Ausparken dauert 9 Minuten und scheitert: das Auto steht unter Gas an einem Laternenmast; bei Schritttempo schwenkt die Nase 60° in einer Sekunde | teils belegt | T-VEH-08; Rückmeldung bei Kontakt: zweite Welle |
| F-3-6 | schwer | Die Kiste schwebt wieder an Jasons Oberarm und schneidet durch Arm und Körper | im Code belegt | T-MIS-09 |
| F-3-8 | schwer | Die Kreuzung neben der Kiste ist rund 49 Sekunden lang verkeilt; Jason muss über den Gehweg | im Code belegt (Fahrer fahren in die Kreuzung, ohne Ausfahrt und Querverkehr zu prüfen) | T-OW-23 |
| F-4-4 | schwer | Vier Schüsse in den Boden: ein Stern, ein Polizist steigt aus und erschießt den stillstehenden Jason in 1–2 Sekunden | im Code belegt (Festnahme ist abgeschaltet, solange eine Story-Mission läuft) | T-OW-25: behoben und zusammengeführt (`20437a9e`): erst Festnahme, Schüsse nur bei Bedrohung; nur ohne Bild geprüft |
| F-4-5 | schwer | Tod in The Route: kein „WASTED“, kein Krankenhaus; Jason steht wieder am ersten Schritt, die ganze Fahrt ist verloren | im Code belegt | T-MIS-10 |
| F-4-7 | schwer | Hinterhalt in Dead Drop: Jason fällt in 2,3 Sekunden von 100 auf 0, ohne roten Rand, Trefferrichtung oder Zucken | im Code belegt | T-GP-06: behoben und zusammengeführt (`8501a23a`), nur ohne Bild geprüft; echte Grafikkarte offen |
| F-4-10 | schwer | Dead Drop ist bis zum Hinterhalt stumm: keine Musik, kein Straßengeräusch (gemessen: digitale Null) | vermutet (gemessen, nicht gehört) | zweite Welle (Ton) |
| F-5-1 | schwer | Hinterhalt erneut verloren: ein Gegner über die Straße bringt Jason in 0,3 Sekunden von 100 auf 58; 25 Schüsse, 1 Treffer | vermutet (gleiche Ursache wie F-4-7; Runde 5 wurde nicht mehr analysiert) | T-GP-06: behoben und zusammengeführt (`8501a23a`), nur ohne Bild geprüft |
| F-5-2 | schwer | In der Garage verlässt die Kamera beim Drehen das Gebäude; man sieht kurz die Straße, Jason ist weg | vermutet (Runde 5 wurde nicht mehr analysiert) | T-CAM-01 |
| F-5-4 | schwer | Mit dem Rücken zur Wand sitzt die Kamera beim Zielen in Jason: hohle Jacke, lose Haare und Augen im Bild, über 2 Sekunden lang | vermutet (gleiche Klasse wie F-1-1; Runde 5 wurde nicht mehr analysiert) | T-CAM-01 |
| F-1-2 | leicht | Sprüche von Passanten stehen doppelt im Bild: als riesige Schrift in der Straße und als Untertitel | im Code belegt | am aktuellen Stand großteils behoben, im gespielten Stand nicht |
| F-1-5 | leicht | „[Y] Get in“ steht dauerhaft im Bild, obwohl kein Auto erreichbar ist; an der Beifahrertür tut Y nichts (3 von 3) | im Code belegt | T-MIS-09, T-VEH-10 |
| F-1-10 | leicht | Kamera steht hinter einem Müllcontainer, das eigene Auto ist verdeckt | im Code belegt | T-CAM-01 |
| F-1-15 | leicht | Das Auto, das Sam „dagelassen“ hat, steht auf dem Zebrastreifen einer Kreuzung halb in der Fahrspur | im Code belegt | T-CINE-01: behoben und zusammengeführt (`29c9efe8`): 6 falsch stehende Missionsautos vorher, 0 nachher |
| F-1-17 | leicht | Stau hinter Sams Auto, ein Streifenwagen steht quer in der Kreuzung | vermutet | T-OW-25: Streifenwagen-Hälfte behoben (`20437a9e`); der Stau hinter Sams Auto gehört zu T-CINE-01 |
| F-1-20 | leicht | Gleiche Fassaden und Schilder wenige Blocks auseinander; nachts kein Scheinwerferkegel; die Steuerungsliste im Auto verschwindet nie | im Code belegt | zweite Welle (T-LOOK-15, T-UI-07); Fassaden gehören zu Stufe 3 |
| F-2-1 | leicht | Im Hof neben dem gelben Haus bewegt sich Sams Auto trotz Vollgas keinen Zentimeter | vermutet (vermutlich niedrige Palette) | T-VEH-08, T-VEH-09 |
| F-2-6 | leicht | Stadtkarte mit dem Gamepad: nicht auf die Stadt zentriert, links 40 % leer, der Norden abgeschnitten | im Code belegt | zweite Welle (T-UI-07) |
| F-2-11 | leicht | Ein Auto steht 1 Minute 45 Sekunden in seiner Spur, ein Taxi wartet dahinter | – (Beleg unklar) | T-OW-23 |
| F-3-2 | leicht | Rechtsabbiegen an der Ecke: das Auto wird zurückgedreht und steht | vermutet (Passant oder Bordstein) | T-VEH-09 |
| F-4-6 | leicht | Die Pistole des Polizisten schwebt einen halben Meter vor seinen Händen | im Code belegt (Gegenprobe auf echter Grafikkarte offen) | am aktuellen Stand behoben, im gespielten Stand nicht |
| F-4-8 | leicht | Zielen mit dem Gamepad: gleichmäßige Drehung ohne Kurve, keine Zielhilfe | vermutet (die gemeldete Beschleunigung hat die Analyse widerlegt) | T-GP-06: Zielhilfe und Kurve für das Gamepad zusammengeführt (`8501a23a`); niemand hat es mit echtem Gamepad gespielt |
| F-4-9 | leicht | „MISSION FAILED – Jason died“ bleibt im nächsten Versuch mitten im Bild stehen, genau über den Gegnern | im Code belegt | T-MIS-10 |
| F-4-12 | leicht | Kleine Lenkbewegungen (unter 0,2 am Stick) werden verschluckt | im Code belegt | T-VEH-08 |
| F-5-3 | leicht | Bei Treffern erscheint kurz eine flache graue Scheibe; die Pistole eines toten Gegners hängt in der Luft | vermutet | T-GP-06: Scheibe (Splitter-Textur neu) und hängende Pistole behoben (`8501a23a`); Splitter noch in keinem Spielbild gesehen |
| F-3-1 | kosmetisch | Zwei Autos nebeneinander tragen dasselbe Kennzeichen | im Code belegt | zweite Welle (Kennzeichen) |
| F-3-9 | kosmetisch | 7 bis 9 Passanten stehen Schulter an Schulter in einer Reihe am Bordstein | vermutet (Palme in der Lauflinie, kein Ausweichen) | zweite Welle (Passanten) |
| F-4-1 | kosmetisch | Ein Passant grüßt mit „Evening.“ um 13:52 Uhr in praller Sonne | im Code belegt | zweite Welle (Sprüche nach Tageszeit) |
| F-4-11 | kosmetisch | Dead Drop zeigt „[F] Get in“ (Tastatur), obwohl das Menü mit dem Gamepad bedient wurde | im Code belegt | zweite Welle (T-UI-07) |

## Zurückgezogen oder kein Fehler

- **F-2-3** – „Handbremse hält kaum“ – zurückgezogen: das Bild kam verzögert an, der Clip zeigt einen normalen Halt.
- **F-2-4** – „Auto bleibt neben Jasons Auto stehen“ – kein Fehler: laut Analyse eine normale Rotphase (15 von 26 Sekunden).

## Was gut war

- **OK-1-1** – Die Kamera dreht zu Fuß gleichmäßig (rund 145–150° je Sekunde) und umrundet die Laderampe, ohne in die Fassade zu geraten.
- **OK-2-1** – Speichern und Fortsetzen nach einer bestandenen Mission funktioniert: Ort, 500 $ und Pistole bleiben (nur die Uhr springt zurück).
- **OK-2-2** – Der Laden „Vega Liquor & Deli“ ist von der Straße aus betretbar, innen beleuchtet und eingerichtet; die Kamera bleibt sauber im Raum.
- **OK-3-1** – Ein geparktes Auto lässt sich von der Beifahrerseite mit einem Druck nehmen und gehorcht sofort.
- **OK-3-2** – Das nächste geparkte Auto lässt sich mit der Kiste nehmen; die Kiste wird geladen (nur sagt das Spiel es nicht).
- **F-3-7** – Ein gewöhnliches geparktes Auto fährt mit geladener Kiste – die Sackgasse F-2-15 betrifft nur Autos aus dem fließenden Verkehr.
- **OK-4-1** – Die Garage in Dead Drop sieht auf der echten Grafikkarte gut aus (Licht, Werkbank, Regale, Einschusslöcher).
- **OK-4-2** – Dead Drop hat einen echten Kontrollpunkt: nach dem Tod steht Jason wieder vor der Garage (2 von 2).
- **OK-4-3** – Mit ruhiger Lenkung fährt das Auto 330 m sauber in der Spur durch den Verkehr.
- **OK-5-1** – Nachladen und Ducken funktionieren; Paletten und Werkzeugkiste halten Kugeln wirklich auf.

## Was daraus gemacht wird

| Strang | Inhalt | Stand bei Berichtsschluss |
|---|---|---|
| T-CAM-01 | Kamera zu Fuß, hinter dem Auto und im Flugzeug bleibt aus Wänden, Autos und Figuren | umgesetzt in Teilen, wird fortgesetzt |
| T-VEH-08 | Lenkung und Pedale für Tasten, Browser-Pad und Stick; Rückwärtsgang | umgesetzt, Prüfung und Zusammenführen laufen |
| T-VEH-09 | Auto wird nicht mehr weggeschleudert; Schaden ist sichtbar statt lautlos | umgesetzt in Teilen, wird fortgesetzt |
| T-VEH-10 | Übernommenes Auto gehorcht sofort; kein Einsteigen in fahrende Autos; beide Türen | in Arbeit, wird fortgesetzt |
| T-OW-23 | Verkehr blockiert, drängt und schiebt nicht mehr | umgesetzt in Teilen, wird fortgesetzt |
| T-MIS-09 | The Route: eindeutige Ziele, Hinweise nur für das, was gerade geht; die Kiste wird getragen und geladen | umgesetzt, Prüfung und Zusammenführen laufen |
| T-MIS-10 | Kontrollpunkt je Schritt, Fehlschlag-Bildschirm, Fortsetzen in Los Angeles | umgesetzt in Teilen, wird fortgesetzt |
| zweite Welle | Polizei, Rückmeldung im Kampf, Ton in Dead Drop, Gesprächszonen, Dämmerung und Scheinwerfer, Passanten, Karte und Hinweise, Kiste abladen, Kennzeichen | noch nicht begonnen |

Am 24.12. um 20:52 MEZ hat das Nutzungslimit des Kontos alle Reparatur-Agenten mitten in der Arbeit gestoppt; seit dem
25.12., 00:50 MEZ, werden die Stränge mit dem gesicherten Stand fortgesetzt. Kein Strang ist zusammengeführt oder im Gesamttest.

Die vier Stufen, in denen wir jeden Fund führen:

1. **live reproduziert** – auf der echten Grafikkarte gesehen und belegt (alle Funde oben);
2. **Ursache im Code belegt** oder **vermutet** – Spalte „Ursache“;
3. **lokal getestet** – erst wenn der Test des Strangs auf dem alten Stand rot und auf dem neuen grün war; das steht in der
   Übergabenotiz des Strangs (`Docs/Handoffs/claude-code/T-*.md`);
4. **vollständig abgenommen** – Gesamttest grün **und** auf einer echten Grafikkarte nachgespielt. Das hat noch kein Fund.

## Bilder aus Runde 5 ohne Fundtext

Der fünfte Spieler hat sechs Belegbilder gesichert, zu denen er vor dem Abbruch keinen Fund mehr geschrieben hat. Sie sind
deshalb **nicht** in der Tabelle gezählt. Was die Dateinamen sagen (ungeprüft, nicht analysiert):

- `C2_F-5-5_look_through_car_roof_on_foot.jpg` – zu Fuß schaut die Kamera durch ein Autodach (Kamera, T-CAM-01)
- `C6_F-5-6_crate_seen_only_at_4m.jpg` – die Kiste ist erst aus 4 m zu erkennen (Missionsführung)
- `C6_F-5-7_crate_on_back_Y_nothing_at_fender.jpg` – Kiste auf dem Rücken, am Kotflügel passiert bei Y nichts (T-MIS-09)
- `C4_F-5-8_oncoming_pushes_loaded_sedan_back.jpg` – Gegenverkehr schiebt das beladene Auto zurück (T-OW-23, wie F-3-3)
- `C9_F-5-6_woman_bent_pose.jpg` – Passantin in gekrümmter Haltung (Animation; die Nummer ist doppelt vergeben)
- `C10_F-5-1_dies_second_gunman_behind_red_text.jpg` – gehört zu F-5-1

## Dateien in diesem Ordner

- `findings.md` – alle Funde im Wortlaut der Spieler (englisch), mit Ort, Wiederholung und Belegen
- `analysis_turn1.md` bis `analysis_turn4.md` – Ursachen im Quelltext von `b2eaa57c`, mit Datei und Zeile
- `handover.md` – letzte Übergabe zwischen den Spielern
- `evidence/` – Belegbilder von der echten Grafikkarte (RTX 4090, Build `307f53d5`)
