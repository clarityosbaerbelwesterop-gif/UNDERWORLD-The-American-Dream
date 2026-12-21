# Bericht GPU-Abnahme (C1 / T-BUILD-02) – ehrlicher Ist-Stand

**Datum:** 2026-12-13 (MEZ) · **Autor:** Claude Code · **Branch:** `agents/claude-code` · **Bilder:** `Docs/Reports/renders_gpu/`

## 1. Kurzfassung (bitte zuerst lesen)
- **Hier gibt es keine Grafikkarte.** Der Cloud-Container hat 4 CPU-Kerne (Intel Xeon 2,1 GHz), 15 GB RAM und **keine GPU**. Remote Control ist auf keinem PC eingerichtet.
- Alle Bilder und Videos sind echt: **Forward Plus** (der Renderer des fertigen Spiels), Godot 4.7.2.
- Gerendert wird aber mit **lavapipe**, das ist Vulkan auf der CPU. Das sagt etwas über den **Look**, aber **nichts über die Leistung**.
- **FPS (Durchschnitt und 1 % Low) konnte ich deshalb nicht messen.** Jede FPS-Zahl von hier wäre falsch.
- Als Ersatz gibt es einen **Benchmark-Modus im Spiel** (Abschnitt 5). Wer eine Grafikkarte hat, startet das Spiel mit `-- --uw-bench`. Nach etwa 2,5 Minuten liegt eine Datei mit FPS-Durchschnitt, 1 % Low und Hardware-Namen vor.
- **Von Hand gespielt habe ich nicht**, das kann hier niemand. M01 spielt ein Autopilot von Anfang bis Ende durch, nur über Tasten und Maus („MISSION PASSED“). Das ist Teil des Merge-Gates (`test_playthrough`). LA und NY habe ich mit der echten Spielkamera durchfahren und fotografiert.
- **Ehrliches Urteil zum Look:**
  - Das Spiel wirkt noch wie ein **Blockout**: einfache Kästen, leere Flächen, zu helle Gehwege, starker Dunst.
  - Am besten wirkt die LA-Straße auf Augenhöhe: Backstein, Feuertreppen, Palmen, Läden, Schilder.
  - Am schlechtesten wirken das M01-Level (eine einzelne Straße auf einer leeren braunen Ebene) und die Zielhaltung von Jason.

## 2. Wie gemessen wurde
| Was | Wie | Ergebnis |
|---|---|---|
| Renderer | `Tools/godot_phase8_capture.sh --renderer fwdplus` (Forward Plus / Vulkan / lavapipe) | Bilder 1920×1080, auf jedem Bild steht „forward_plus on lavapipe“ |
| LA mit der Spielkamera | `Tests/tools/capture_gpu_acceptance.gd`: Jason, Zielen, Waffe in der Hand, Verkehrsauto, Regen-Nacht, Luftbild | 6 Bilder + `metrics.json` |
| M01 | Aufnahme der Shipping-Szene `Game_M01.tscn` | 7 Bilder |
| NY | Aufnahme `NY_World` | 4 Bilder |
| Effekte (C3) | `capture_fx.gd`, `capture_shot_fx.gd`, Video `record_shot_fx.gd` | 14 Effekte, 7 Schuss-Bilder, 1 Video |
| Fahrt durch LA | Video `record_bench_drive.gd` (gleiche Strecke wie der Benchmark) | siehe Abschnitt 4 |
| Linux-Build | `Tools/build/build_linux.sh` (Export + Start-Check ohne Fehler) | siehe Abschnitt 4 |
| M01 durchspielbar | `Tests/test_playthrough.gd` im Gate (nur Eingaben, Seed 2) | PASS im letzten Gate-Lauf |

## 3. Bilder und was daran schlecht ist
Alle Bilder: Forward Plus auf lavapipe (CPU), **keine GPU**.

### 3.1 LA mit der Spielkamera – `renders_gpu/T-BUILD-02/la_acceptance_fwdplus_lavapipe.jpg`
| Bild | Gut | Schlecht |
|---|---|---|
| 01 Straße, Mittag | Backsteinhäuser, Feuertreppen, Palmen, Laden „Liquor & Deli“, Leute auf dem Gehweg. Liest sich als LA-Wohnstraße. | Gehwege fast weiß, wirken wie Schnee, die Häuser fast schwarz. Ursache sind zu dunkle Fassaden-Texturen (Punkt 4 der Fehlerliste). Fassaden sind glatte Kästen ohne Tiefe. Die Pistole ist nur ein Punkt an der Hand. |
| 02 Zielen | Kamera geht über die Schulter, Fadenkreuz in der Mitte. | **Zielhaltung kaputt:** Hände flach vor dem Gesicht, die Waffe ist nicht zu sehen. Gemessen zeigt der **Lauf 35° neben den Zielstrahl** (nach oben). Ziel ist ≤ 10°. Die Jacke wirkt wie Teppich, die Haare zeigen Streifen, am Kragen sitzt ein schwarzer Block. |
| 03 Waffe in der Hand | – | Die erste Aufnahme hat das Gesicht statt der Waffe gezeigt (Fehler in meinem Aufnahme-Skript). Neu aufgenommen, siehe 4. |
| 04 Verkehrsauto | Straße mit Lagerhalle, Laterne, Hydrant. | In der ersten Aufnahme fehlte das Auto. Mein Skript hatte den Verkehr beim Anhalten gelöscht. Behoben, siehe 4. |
| 05 Nacht + Regen | Straßenlaternen, nasser Asphalt, Stimmung stimmt grob. | **Goldene Glitzerpunkte** auf der nassen Straße (Specular-Flimmern). Zebrastreifen nachts fast weiß. Vom Regen sieht man kaum etwas. |
| 06 Luftbild, Abendlicht | Straßenraster, Blöcke, Kreuzungen sind lesbar. | Sehr starker **oranger Dunst** („Mars“). Die Stadt wirkt wie ein Spielzeug-Raster, dazwischen leere Sandflächen, sehr wenig Grün. |
| alle | – | Die Minikarte ist ein graues Platzhalter-Raster. |

### 3.2 M01 „Dead Drop“ – `renders_gpu/T-BUILD-02/m01_fwdplus_lavapipe.jpg`
| Bild | Gut | Schlecht |
|---|---|---|
| 01/04 Start, Jason | Jason, Untertitel und HUD sind lesbar. | Hinter der Kreuzung ist nichts: **leere braune Ebene** bis zum Horizont, dazu ein rosa Kasten in der Luft. Gehwege überbelichtet. |
| 02/03 Auto mit Marco/Sam | Limousine, Figuren im Auto. | Starker Glanzfleck auf der Windschutzscheibe. Am Hinterrad steht vermutlich eine Figur halb im Auto (prüfen in Bewegung). |
| 05 Garage | – | Die Garage ist ein **grauer Kasten** ohne Material, mit einer helleren Torfläche. |
| 06 Übersicht | – | Das Level ist **ein einzelner Straßenstreifen** auf einer leeren Ebene, mit ein paar Häusern. |
| 07 Straße auf Augenhöhe | Bestes M01-Bild: Backstein, Palmen, Laternen, Straßenschilder „Calloway / E Hollow Blvd“. | Ein leeres weißes Schild am Mast. Gehweg überbelichtet. |

### 3.3 New York – `renders_gpu/T-BUILD-02/ny_fwdplus_lavapipe.jpg`
- **Gut:** Backstein-Brownstones, Feuertreppen und Wassertanks auf den Dächern lesen sich als Brooklyn.
- **Schlecht:**
  - Milchiger Nebel über allem.
  - Weiße Gehwege.
  - **Mittelmeer-Pinien**, die es in Brooklyn nicht gibt. Korrektur 14.12.: Es ist die kalifornische Küsten-Eiche `SM_Veg_OakTree_01`, deren Schirmkrone wie eine Pinie aussieht. Neu gebaut ist die London-Platane `SM_Veg_PlaneTree_01` (T-VEG-02), getestet an allen 443 Baumscheiben. Die Auswahl in den Zellen tauscht L9 (`Docs/Handoffs/REQ_L9_NY_STREET_TREE.md`). Vorher/Nachher: `renders_gpu/T-VEG-02/`.
  - Leere Straßen ohne Autos und ohne Fußgänger. **Stimmte im Kern. Meine erste Korrektur („nur ein Aufnahmefehler“) war falsch:**
    - Die Systeme laufen: 10 Autos und 18 Fußgänger um Jason, wie in LA. Das prüft `test_world_ny` (mit Gegenprobe).
    - Im Bild waren davon aber kaum welche: gemessen im Schnitt 0,0 Autos und 1,9 Fußgänger je Straßenblick. Sie verteilten sich gleichmäßig auf rund 4 km Straße um Jason, die Kamera sieht davon etwa 150 m.
    - Behoben mit T-OW-11 (Leben dort, wo die Kamera hinschaut), siehe Punkt 9 und `renders_gpu/T-OW-11/`.
  - Flache Kastendächer.
  - Die Minikarte ist ein Platzhalter.

### 3.4 Effekte (C3, T-FX-02) – `renders_gpu/T-FX-02/`
- **Gut:**
  - Einschusslöcher (Kern, heller Rand, Risse).
  - Mündungsfeuer als Stern von hinten, als Flammenzunge von der Seite.
  - Leuchtspur bei Nacht.
  - Messinghülsen fliegen nach rechts und bleiben liegen.
  - Funken auf Metall, Explosion mit Feuerball.
- **Schlecht:**
  - Einschläge in Beton, Glas, Holz und Blut sind noch klein.
  - Dampf, Rauch und Reifenrauch sind kompakte „Blumenkohl“-Bälle statt Schwaden.
  - Das Mündungsfeuer bei Tag von vorn ist ein weißer Fleck.
  - Das Licht des Mündungsfeuers färbt nachts die ganze Wand orange.

## 4. Nachgeholt in dieser Sitzung
| Was | Ergebnis |
|---|---|
| Bild 03 „Waffe in der Hand“ | Neu aufgenommen. Die Pistole ist jetzt in der Hand zu sehen und sitzt am Hand-Socket (`hand_to_grip_m` = 0,0). **Aber die Finger greifen nicht:** Die Hand ist offen, der Daumen steht gerade nach vorn, und der Griff steckt durch die Finger. Nahbild `renders_gpu/T-BUILD-02/hold_grip_crop_fwdplus_lavapipe.jpg`, als Nachtrag in `REQ_L11_L13_AIM_POSE.md` (L13/L11). Die Jeans zeigt ein grobes, sich wiederholendes Stoffmuster (L12) |
| Bild 04 „Verkehrsauto“ | Neu aufgenommen. Ein gelbes Taxi aus dem echten Verkehr, nur für das Bild angehalten. Es liest sich klar als Auto, mit Schild, Sitzen, Lenkrad und Felgen. **Fehler:** Die Dachsäulen stehen aus der Karosserie heraus. Die A-Säule ragt vor der Scheibe über die Motorhaube, die C-Säule hinten über den Kofferraum. Die Scheiben sind fast unsichtbar. Das ist `VH_Taxi_NY_01` (Fehler 14) |
| Linux-Build | **OK.** `Tools/build/build_linux.sh` (Release-Export): `Underworld.x86_64` 71 MB plus `Underworld.pck` 443 MB. Der Startversuch (`--headless --quit-after 300`) läuft sauber: „GameBoot -> M01 Dead Drop“, ohne Fehler. Spielen ohne Grafikkarte geht nicht; ob der Build auf einer GPU flüssig läuft, zeigt erst der Benchmark (Abschnitt 5) |
| Video Effekte | `renders_gpu/T-FX-02/shot_fx_fwdplus_lavapipe.mp4` – 10 s, Bild für Bild angesehen. Pro Schuss ein Mündungsfeuer, Hülsen fliegen nach rechts, Funken auf Metall, Einschusslöcher sammeln sich. Schwächen: Von hinten über die Schulter ist der Feuerball größer als die Waffe. Leuchtspuren, die von der Kamera wegfliegen, sind kaum zu sehen. Die Metallkiste rendert schwarz |
| Video Fahrt LA (Tag, dann Nacht im Regen) | `renders_gpu/T-BUILD-02/la_drive_fwdplus_lavapipe.mp4` – 20 s: dieselbe Runde wie der Benchmark, 7 s mittags, dann 7 s nachts im Regen. Verkehr, Fußgänger, Ampeln und Untertitel laufen. **Nachts spiegeln sich jetzt die Scheinwerfer eines Autos zusammenhängend auf der nassen Straße** (Fix T-LOOK-03). Schwächen: kein sichtbarer Regen, und Tankstellen- und Ladendächer glühen nachts reinweiß (Fehler 15). Bei 960×540 überdeckt der Untertitel die Munitionsanzeige (Fehler 16). Der Benchmark lief dabei mit: auf lavapipe 2,1 FPS im Schnitt bei 960×540. Das beweist nur, dass die Messung bis zur Datei funktioniert, **keine Leistungszahl** |

## 5. FPS messen: so geht es auf einem PC mit Grafikkarte
Neu: **Benchmark-Modus** (`GodotProject/Scripts/tools/perf_bench.gd`, Test `test_perf_bench.gd`, Sabotage `UW_BENCH_SABOTAGE=low|warmup`).
1. Das Spiel mit dem Zusatz `-- --uw-bench` starten. Es gibt zwei Wege:
   - mit dem Linux-Build: `./Underworld.x86_64 -- --uw-bench`;
   - mit Godot 4.7.2 aus dem Repo: `godot --path GodotProject -- --uw-bench`.
2. Das Spiel fährt allein eine feste Runde durch LA, etwa 58 km/h auf der Höhe einer Verfolgerkamera. Zuerst 60 Sekunden mittags, dann 60 Sekunden nachts im starken Regen. Verkehr und Fußgänger sind an, VSync ist aus.
3. Danach beendet sich das Spiel. Die Datei `bench_<Datum>.json` liegt neben dem Spiel, beim Start aus dem Editor im Godot-Benutzerordner unter `bench/`. Darin stehen:
   - FPS-Durchschnitt, 1 % Low und 0,1 % Low, 99-%-Frametime und Ruckler über 50 ms;
   - Draw Calls und Grafikspeicher;
   - die Hardware: Grafikkarte, Treiber, CPU, RAM, Betriebssystem.
4. Andere Auflösung: Engine-Argumente vor das `--` schreiben, zum Beispiel `--resolution 2560x1440` oder `--fullscreen`. Andere Dauer: `--uw-bench-secs=30`.

**Definition:** 1 % Low = 1000 ÷ Mittelwert der langsamsten 1 % aller Frames. Die ersten 3 Sekunden jedes Abschnitts zählen nicht (Streaming), ihre Ruckler werden aber als `warmup_hitches` mitgezählt.

## 6. Zähler (Renderer-unabhängig, 1920×1080, LA)
| Bild | Draw Calls | Dreiecke | Objekte | Verkehr / Fußgänger |
|---|---|---|---|---|
| 01 Straße Mittag | 2.401 | 608.560 | 5.396 | 10 / 18 |
| 02 Zielen | 2.127 | 561.947 | 4.341 | 10 / 18 |
| 05 Nacht + Regen | 2.910 | 660.728 | 6.054 | 10 / 18 |
| 06 Luftbild | 1.505 | 322.838 | 4.444 | 10 / 18 |

- 9 Zellen geladen, etwa 21.000 Nodes.
- **Grafikspeicher laut Godot: 1.523–1.557 MB Texturen, 1.650–1.684 MB gesamt.**
- Achtung: Alle Texturen des Projekts zusammen sind auf der Platte nur **397 MB** groß (VRAM-komprimiert). Der hohe Wert stammt wahrscheinlich von Render-Puffern und Schattenkarten, oder davon, dass lavapipe komprimierte Formate entpackt. Das muss **auf einer echten GPU** gemessen werden; der Benchmark schreibt den Wert mit.
- Bleibt er bei 1,6 GB, sind Grafikkarten mit 4 GB knapp.
- **Einordnung:** 2.400–2.900 Draw Calls in einer Straßenszene sind für Forward Plus auf einer Mittelklasse-GPU vermutlich machbar. Es ist aber viel für so wenig sichtbaren Inhalt. Zusammenfassen von Straßenmöbeln und Fassaden (C12) bringt hier am meisten.

## 7. Fehlerliste nach Priorität
Die Punkte 14–16 kamen im dritten Durchgang dazu, Punkt 17 bei T-VEH-06 (14.12.), 18 und 19 nach dem team-1-Merge vom 14.12., 20 beim Dunst-Vergleich (T-LOOK-04). Sie stehen deshalb am Ende.

| # | Prio | Fehler | Beweis | Zuständig |
|---|---|---|---|---|
| 1 | P1 | Zielhaltung: Lauf 35° neben dem Zielstrahl, Waffe beim Zielen unsichtbar. Ohne Zielen greifen die Finger nicht um den Griff (Bild 03) | Bild 02, `barrel_vs_aim_deg` = 35,0 | **L13** Clip + **L11** Hand-IK (`REQ_L11_L13_AIM_POSE.md`); Test baue ich (C2), sobald der Clip da ist |
| 2 | P1 | Keine echte FPS-Messung | kein GPU hier | **Bärbel / GPU-PC**: Benchmark laufen lassen (Abschnitt 5), Datei schicken |
| 3 | P1 | M01: Straße auf leerer brauner Ebene, rosa Kasten, Garage grauer Kasten | M01 01, 05, 06 | **L9** (Level/Kit) |
| 4 | P1 | Gehwege wirken wie Schnee (LA, M01, NY). **Ursache gemessen:** Die Fassaden-Texturen sind 2–15× zu dunkel (Stuck linear 0,07–0,09 statt 0,35–0,60; Kalkstein 0,03 statt 0,4). Die Belichtung gleicht das aus, und alles andere läuft in die Sättigung | LA 01: Wände 28–44, Gehweg 133–161; Texturmessung | **L9** `kit.py` (`REQ_L9_FACADE_ALBEDO.md`), danach Belichtung **Claude Code C12** |
| 5 | P2 | Nasse Straße glitzert golden: **teilweise behoben** (T-LOOK-03, Vorher/Nachher `renders_gpu/T-LOOK-03/`). Im Spielbild 05 ist der Funkelanteil auf der Fahrbahn um 45 % und auf dem Gehweg um 29 % gesunken (Pixel mehr als 30 Stufen über ihrer Umgebung). Unten links bleibt goldener Staub sichtbar. Offen: Regen kaum sichtbar, Zebrastreifen nachts zu hell | LA 05, Fahrvideo | **Claude Code C12** (Wetter/Look) |
| 6 | P2 | Dunst/Nebel zu stark (LA orange, NY milchig). **Vorschlag umgesetzt (T-LOOK-04):** LA-Abendlicht Nebeldichte 0,0028 → 0,0012 (Sichtweite 1,4 → 3,3 km), Nebelfarbe entsättigt; NY 0,0040 → 0,0018 (1,0 → 2,2 km). Geprüft mit `test_look_haze` am laufenden Spiel (mit Gegenprobe). **Look-Abnahme durch Bärbel offen.** Offen: Der Himmel am Horizont bleibt abends rosa-orange; NY bleibt blass (Belichtung, Punkt 4) | LA 06, NY; `renders_gpu/T-LOOK-04/haze_before_after_fwdplus_lavapipe.jpg` | **Claude Code C12**, Vorschlag fertig |
| 7 | P2 | Grafikspeicher 1,6 GB (Wert auf GPU prüfen) | Abschnitt 6 | **Claude Code C12** |
| 8 | P2 | Jason: Jacke wie Teppich, Haarstreifen, schwarzer Kragenblock | Bild 02 | **L12** (`REQ_L12_JASON_SHADING.md`) |
| 9 | P2 | NY: kaum Autos und Fußgänger im Bild, Pinien statt Straßenbäume. **Leben im Bild behoben (T-OW-11, 14.12.):** Die Systeme liefen (10 Autos, 18 Fußgänger um Jason), verteilten sich aber gleichmäßig. Im Bild waren im Schnitt 0,0–1,2 Autos und 1,2–2,4 Fußgänger (gemessen, LA und NY gleich). Dazu stand Jason bei den Aufnahmen auf der Fahrspur und hielt genau die Autos auf, die ins Bild gefahren wären. Jetzt entstehen Autos und Fußgänger bevorzugt dort, wohin die Kamera schaut, nah nur da, wo es niemand sieht. Insgesamt sind es gleich viele. Ein neuer Fußgänger geht in die Richtung, die ihn ins Bild führt (Nachbesserung am Abend: Mit Startwert 99 liefen die meisten vom Bild weg, LA nur 1,3 Fußgänger). Über 7 Startwerte gemessen: 2,6–6,6 Autos und 3,4–9,7 Fußgänger im Bild, auch 10 s nach einem Ortswechsel um 220 m (Flatbush 2,7–6,0 / 4,2–8,7). Nichts taucht im Bild auf. Nachbesserung in der Nacht: Fußgänger standen teils aufeinander (bis 3,8 m hoch) und liefen sich Kopf an Kopf fest. Das ist behoben: Jeder hat beim Start Platz, alle gehen rechts, und wer blockiert ist, dreht um. Über 7 Startwerte jetzt 2,6–7,7 Autos und 4,0–10,9 Fußgänger im Bild, niemand höher als 1,2 m. Geprüft mit `test_street_life` (10 Prüfungen, 4 Gegenproben) und `test_ai` (Umdrehen, Gegenprobe). Ehrlich: Die meisten Menschen im Bild sind 40–150 m weit weg und auf 1280×720 klein. Nah an der Kamera sind es noch wenige. Meine erste Korrektur („nur ein Aufnahmefehler“) war falsch. **Baum:** Die kalifornische Eiche ist durch die London-Platane `SM_Veg_PlaneTree_01` ersetzbar (T-VEG-02). `test_street_tree` prüft sie an allen 443 Baumscheiben gegen Häuser, Fahrbahn und Gehweg. Die heutigen Eichen fallen dort dreimal durch: Sie stecken in Fassaden, hängen über der Fahrbahn tiefer als ein Lieferwagen und stehen auf der Laufline der Fußgänger. **Offen:** der Tausch in den Zellen (L9) | NY-Bilder; `renders_gpu/T-OW-11/street_life_before_after_fwdplus_lavapipe.jpg`; `renders_gpu/T-VEG-02/street_tree_before_after_fwdplus_lavapipe.jpg` | Leben im Bild: **Claude Code C6**, erledigt. Baum: **Claude Code C12** Asset und Test erledigt; Auswahl **L9** (`REQ_L9_NY_STREET_TREE.md`) |
| 10 | P2 | Minikarte ist Platzhalter-Raster. **Behoben (T-UI-04):** Die Karte zeigt jetzt Straßen, Gehwege, Bezirke und alle Gebäude-Grundrisse (LA 562, NY 801). Sie dreht mit der Kamera (in den Optionen auf „genordet“ umstellbar), hat eine N-Marke und öffnet sich im schnellen Auto von 150 auf 240 m. Geprüft mit `test_minimap` (mit Sabotage), Bilder `renders_gpu/T-UI-04/` (lavapipe) | alle Spielbilder | **Claude Code C9**, erledigt |
| 11 | P3 | Effekte: kleine Einschläge, Dampf/Rauch als Bälle, Mündungsfeuer bei Tag weiß | T-FX-02-Bilder | **Claude Code C3** |
| 12 | P3 | Glanzfleck Windschutzscheibe; leeres Schild; Figur evtl. im Auto am Hinterrad | M01 02/03/07 | C5 (Glas), L9 (Schild), in Bewegung auf GPU prüfen |
| 13 | P3 | Fassaden ohne Tiefe, Stadt aus der Luft wie ein Raster | LA 01, 06 | **L9** (Kit), C12 (Vegetation) |
| 14 | P2 | Taxi `VH_Taxi_NY_01`: Dachsäulen stehen aus der Karosserie (A-Säule über der Haube, C-Säule über dem Kofferraum), Scheiben fast unsichtbar. **Im Generator behoben (T-VEH-06), für alle 6 Straßenautos:** Die Säulen liegen jetzt flach auf der Scheibe, die Seitenscheibe sitzt auf der Tür, die Scheiben sind getönt (Deckkraft 0,5). Getestet mit `test_vehicle_greenhouse` (mit Sabotage). Bilder: `renders_gpu/T-VEH-06/` (lavapipe, kein GPU). Die Autos bleiben Rohbau-Qualität, kein unabhängiges Kunst-Review | Bild 04; T-VEH-06-Bilder | **Claude Code C5** |
| 15 | P3 | Nachts glühen Tankstellen- und Ladendächer reinweiß (Licht zu hell oder Emission zu stark) | Fahrvideo 12–17 s | **Claude Code C12** |
| 16 | P2 | Die Spielanzeige wächst nicht mit der Auflösung mit. Bei kleinen Fenstern (960×540) nimmt sie doppelt so viel vom Bild ein, und der Untertitel überdeckt die Munitionsanzeige. **Behoben (T-UI-03), ohne die Projekteinstellung „stretch“ (gehört der Regie):** Beide Spielanzeigen und die Menüs rechnen in einem festen 1920×1080-Raster und werden aufs Fenster hochgerechnet. Sie behalten bei jeder Auflösung ihren Anteil am Bild. Lebensbalken, Minikarte, Munition und Untertitel haben feste, getrennte Plätze. Der Test fand dabei noch eine Überlappung, die bei jeder Auflösung bestand: Der Lebensbalken lag auf der Minikarte. Die ist mit behoben. Geprüft mit `test_hud_scale` (mit Sabotage) | Fahrvideo 6–9 s | **Claude Code C9**, erledigt |
| 17 | P1 | Lenkrad-Punkt `SOCKET_SteeringWheel` lag 35 cm **hinter** dem Fahrersitz und mittig im Auto. Seit team-1 die Hand-Führung eingeschaltet hat, zog sie Jasons Hände nach hinten. Der Test `test_vehicle` schlug fehl, die Abnahme (RUN_ALL) war rot. **Im Generator behoben (T-VEH-06):** Der Punkt sitzt jetzt auf der Lenkradmitte, und der Test ist wieder grün. **Offen:** Die Hand-Führung legt die Hände über Kreuz ans Lenkrad, die linke Hand liegt rechts | `test_vehicle`, Messung in `REQ_L11_STEERING_HANDS.md` | Punkt: **Claude Code C5** (erledigt); Hände: **L11/L13** (`REQ_L11_STEERING_HANDS.md`) |
| 18 | **P0** | **Jason ist weiß mit schwarzen Flecken, weiße Splitter um den Kopf.** Kam mit dem team-1-Merge vom 14.12. (`SK_Jason.glb` aus `348af03`, L12). **Ursache gemessen:** Die neuen LOD1/LOD2-Meshes haben weder UVs noch Material und werden ab 0 m gezeichnet. Das volle Modell hat keine Sichtweite, also liegen zwei Modelle übereinander. Die Gate-Tests fangen das nicht. Neues Prüfwerkzeug `Tests/tools/audit_lods.gd`: 1 von 22 Figuren betroffen | `renders_gpu/T-UI-04/jason_lod_bug_fwdplus_lavapipe.jpg` | **L12** (`REQ_L12_JASON_LOD.md`) |
| 19 | **P0** | **Gesamt-Gate (RUN_ALL) rot** in `test_world_collision`: 13 LA-Bauteile haben schlechtere Kollision als die Basislinie. Am stärksten Hangar (Durchlauf 0 → 79), Markise (unsichtbare Wand 0 → 434) und Ausleger-Schild (0 → 246). Die Summen sind besser geworden. Gegenprobe: Mit dem Bausatz von vor dem team-1-Merge ist der Test grün. Bisher war das verdeckt, weil das Gate vorher bei `test_vehicle` abbrach (Punkt 17) | `REQ_L9_KIT_COLLISION.md` (Tabelle je Bauteil) | **L9** |
| 20 | P3 | Ladenschild „VEGA LIQUOR & DELI“ an der LA-Straße ist spiegelverkehrt („ILED & ROUQIL AGEV“) | `renders_gpu/T-LOOK-04/haze_before_after_fwdplus_lavapipe.jpg`, zweite Zeile links | **L9** (Gebäude, `buildings.py`) |

## 8. Empfehlung
1. **Bärbel, bitte einmal auf einem PC mit Grafikkarte den Benchmark laufen lassen.** Die JSON-Datei schickst du an mich oder legst sie unter `Docs/Reports/renders_gpu/bench/` ab. Erst dann haben wir echte FPS-Werte.
   - Alternative: Remote Control einschalten, dann kann ich selbst auf deinem PC messen.
2. Die Punkte, die bei mir liegen (5, 7, 15, Belichtung nach 4), arbeite ich als Nächstes ab, mit Vorher/Nachher-Bildern. Erledigt: 14 und 17 (T-VEH-06), 16 (T-UI-03), 10 (T-UI-04), 9 Leben im Bild (T-OW-11) und Baum-Asset (T-VEG-02; der Tausch in den Zellen liegt bei L9). 6 ist als Vorschlag fertig (T-LOOK-04) und wartet auf Bärbels Look-Abnahme.
3. **L9, L11, L12, L13** bekommen ihre Punkte über die REQ-Dateien und die Regie. **Dringend (P0): 18 (L12, Jason-LODs) und 19 (L9, Kollision, Gesamt-Gate rot).**
