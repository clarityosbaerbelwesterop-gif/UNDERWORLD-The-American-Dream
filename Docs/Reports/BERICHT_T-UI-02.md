# Bericht T-UI-02 – Optionen und Barrierefreiheit, Pad-Bedienung der Menüs

**Stand:** 2026-12-11 · **Branch:** `claude/t-ui-02-options-accessibility` · **Status:** WIP / zur Prüfung (Bot 1 merged)

## Kurzfassung

Das Optionsmenü kannte bisher drei Einstellungen (Lautstärke in dB, Maus, FOV), und das FOV wirkte nicht.
Mit dem Pad ließ sich kein Menü bedienen. Ein Druck auf **B** im Spiel öffnete das Pausenmenü. B ist aber
Ducken. Jetzt gibt es ein vollständiges Optionsmenü mit Tastatur, Maus und Pad. Jede Option wirkt
sofort, wird gespeichert und ist im Test einmal an, einmal aus und nach dem Neuladen geprüft.

## Gefundene Fehler (vorher)

| # | Fehler | Ursache | Behoben durch |
|---|---|---|---|
| 1 | Pad **B** (Ducken) öffnet die Pause | Pausenmenü reagierte auf `ui_cancel`, und B ist auch Ducken | Pause nur noch auf `pause` (Esc, **P**, Start). B ist im Menü „Zurück“, im Spiel nie Pause. |
| 2 | Mit dem Pad konnte man im Menü navigieren, aber **nichts drücken und nicht zurück** | Godot 4.7 belegt `ui_accept`/`ui_cancel` nur mit Tasten (geprüft: Enter, KP Enter, Space bzw. Esc) | `setup_input_map.gd` (TD-010): `ui_accept` + Pad A, `ui_cancel` + Pad B |
| 3 | FOV-Schieber wirkungslos | Der Schieber schrieb in `Camera3D.fov`, die Kamera-Rig überschreibt das jedes Frame | Einstellung geht an die Rig (`fov`, `aim_fov` = FOV − 15). Fahrzeugkameras verschieben ihre Kurve um denselben Betrag. |
| 4 | Einstellungen nur aus dem Hauptmenü geladen | `load_and_apply` lief nur im Hauptmenü, das Spiel startet aber direkt in `Game_M01` | Laden beim Boot (Audio-Autoload). Neue Rigs übernehmen die Werte in `_ready`. |
| 5 | Grafik „Hoch“ brachte SDFGI nicht zurück | `sdfgi = sdfgi and q>=2` verlor die Szenenwahl | Szenenwahl wird gemerkt (Meta) |

**Erst durch die Engine-Aufnahmen gefunden** (die Tests waren grün, das Bild war es nicht):

| # | Fehler im Bild | Ursache | Behoben durch | Neuer Test |
|---|---|---|---|---|
| 6 | Zwei **leere dunkle Balken** unten im Bild | Leere Untertitel-Labels zeichneten ihren Hintergrund. Beide HUDs haben eines. | `UWSettings.set_subtitle()`: leerer Text blendet das Label aus | Leerer Untertitel: beide Labels unsichtbar |
| 7 | Pausenmenü **nicht zentriert** (obere linke Ecke in der Bildmitte) | `PRESET_CENTER` ohne Wachstumsrichtung „beide“. Das Panel wuchs nach rechts unten. Bestand schon vor diesem Auftrag. | `grow_horizontal/vertical = BOTH` | Panel-Mitte = Bildmitte; ohne Fix 438 px daneben (FAIL), mit Fix 0 px |
| 8 | Schieber ohne Zahl, Liste klebt am Rand, Panel durchscheinend | – | Zahl neben jedem Schieber (live und nach Zurücksetzen), 18 px Innenrand, Panel 92 % deckend | Schieber zeigt 85 beim Ziehen, 70 nach `refresh` |

## Was jetzt da ist

- **Anzeige:** „Show HUD“ steht als erste Zeile im Menü und liegt im Spiel auf der Taste **H**. Aus heißt: nichts auf dem
  Bild, auch keine Untertitel und Hinweise. Abblende und Kinobalken bleiben, sie gehören zur Kamera. Dazu Minimap,
  Untertitel an/aus, Untertitelgröße Klein/Mittel/Groß (22/30/40 px), Hintergrund 0–100 %, FOV 55–100 und Grafikstufe.
- **Audio:** Gesamt, Musik, Effekte (SFX, Waffen, Fahrzeuge, Foley, UI), Ambience und Sprache in Prozent, je Mixer-Bus.
  0 % schaltet den Bus stumm. Alte Dateien mit `volume_db` werden übernommen.
- **Kamera:** Mausempfindlichkeit, Pad-Empfindlichkeit 1–10 (4 = 3 rad/s ≈ 172 °/s, der bisher abgestimmte Wert),
  Y-Achse invertieren.
- **Steuerung:** Zielen und Sprinten jeweils halten oder umschalten. Ein umgeschalteter Sprint endet, wenn der Spieler
  stehen bleibt. **18 Aktionen frei belegbar**, getrennt für Tastatur/Maus und Pad.
  - Nimmt man eine Taste, die schon eine andere Aktion hat, werden die beiden Belegungen getauscht. Es liegen also nie zwei Aktionen auf einer Taste, und keine bleibt leer.
  - Konflikte gibt es nur innerhalb eines Kontexts: zu Fuß oder im Fahrzeug. W bleibt also Gas.
  - Das bewusste Paar auf Pad Y (Interagieren und Einsteigen, TD-010) wandert gemeinsam.
  - Die Belegung erfolgt durch Drücken der gewünschten Taste. Esc bzw. Start bricht ab, nach 8 s ohne Eingabe ebenfalls.
  - „Restore defaults“ setzt alles zurück.
- **Menüs:** Jedes Menü lässt sich allein mit dem Pad bedienen.
  - Der Fokus sitzt beim Öffnen auf einem Element; die Liste scrollt mit dem Fokus mit.
  - B bzw. Esc gehen eine Ebene zurück: Einstellungen → Liste → Weiterspielen.
  - Wird das Pad abgezogen, pausiert das Spiel.
- **Untertitel** bleiben so lange stehen, wie man zum Lesen braucht: 1,2 s plus 14 Zeichen pro Sekunde, mindestens 2,5 s, höchstens 8 s.
  Vorher waren es fest 3 s.

Gespeichert wird in `settings.cfg` neben den Spielständen (`user://`, in Tests `UW_SAVE_DIR`).

## Nachweis

`GodotProject/Tests/test_settings.gd`: **49/49 PASS** (darunter 4 neue Prüfungen aus den Bildfehlern 6–8). Mit `UW_SETTINGS_SABOTAGE=1`
(Einstellungen werden nicht angewendet) gibt es weiterhin **13 FAIL**. Der Test prüft also das Verhalten, nicht sich selbst.

| Option | an | aus / zurück | nach Neuladen |
|---|---|---|---|
| Lautstärke je Bus | SFX bei 50 % = −6,02 dB | Standard 0 dB | ✔ (auch 0 %) |
| FOV | 90 an der Spielkamera | 70 | ✔ |
| Y invertieren | Neigung −0,100 rad | +0,100 rad bei gleicher Mausbewegung | ✔ |
| Pad-Empfindlichkeit | 8 → 6,0 rad/s | 4 → 3,0 rad/s | ✔ |
| Zielen umschalten | Tippen zielt und hält, nächstes Tippen beendet | Halten: nur solange gedrückt | ✔ |
| Untertitel | „Sam: …“, 40 px, Hintergrund 80 % | aus: keines der beiden HUDs schreibt | ✔ |
| Kein HUD | 9 Elemente gezeichnet | **0 + 0 Elemente** (Welt-HUD + Kampf-HUD), auch bei Untertitel, Hinweis und Geldänderung. Gezählt, nicht nach Augenschein. | ✔ (H speichert) |
| Pause | Start, P und Esc pausieren | **B pausiert nicht**; B geht in Einstellungen → Liste → weiter | – |
| Pad-Bedienung | Steuerkreuz erreicht **jedes** fokussierbare Element in Hauptmenü, Einstellungen und Pause (Graph-Lauf mit echten Tastendrücken); A drückt | – | – |
| Neu belegen | Sprung → C tauscht mit Ducken (Space); Pad: Interagieren → X nimmt Einsteigen mit, Nachladen bekommt Y | Standardwerte zurück | ✔ |
| Belegung im Spiel | Über das Menü Sprung → K; die Figur springt danach mit K (0,1 m und mehr) | – | – |

Die Bilder aus der Engine (lavapipe, `Tests/tools/capture_settings.gd`) liegen unter `Docs/Reports/renders_ui02/`:
Einstellungen im Hauptmenü, Untertitel „Groß“ mit Band, dieselbe Straße mit „Kein HUD“ (nichts gezeichnet),
Pausenmenü mit wartendem Rebind („Press a button… (Start cancels)“). Übersicht: `contact_sheet.jpg`.

## Ehrliche Lücken

- **Kein echtes Pad in der Hand.** Alle Pad-Prüfungen laufen mit eingespeisten Ereignissen über den echten Viewport.
  Ein Mensch mit Xbox- und PlayStation-Pad muss das noch einmal durchspielen. Ohne Hardware geht das hier nicht.
- **Tastensymbole je Gerät** (Xbox oder PS, zuletzt benutztes Gerät) gibt es noch nicht. Die Menü-Beschriftung nutzt Xbox-Namen.
- **Weniger Blitze und weniger Bewegung** fehlen als Option. Heute gibt es keine Blitz-, Kamerawackel- oder Head-Bob-Effekte.
  Die Option kommt mit dem ersten solchen Effekt (Mündungsfeuer-Bildschirmblitz, Explosionen).
- **Farbenblind-Modus** und Kontrastprüfung des HUD fehlen. Das ist ein eigener Auftrag.
- **Schwierigkeit und Zielhilfe** gibt es als Option noch nicht.
- **Mausempfindlichkeit in cm/360°** und eine Testfläche fehlen. Heute gilt ein Faktor von 0,2–3,0 auf 0,0025 rad/px.
- Untertitel im Kampf-HUD (M01) laufen weiter auf dem Takt des MissionManagers. Die Lesezeit-Regel gilt im Welt-HUD.
- Visuell nur mit lavapipe geprüft, keine GPU.

## Entscheidung für die Eigentümerin

- Der Menüpunkt „Story“ startet weiter `Game_M01` (Dead Drop), nicht die Open-World-Kette CH1 bzw. den DRAFT-Prolog. Bleibt das so, oder soll „Story“ in die Open-World-Story führen? Nicht geändert, bis entschieden ist.
