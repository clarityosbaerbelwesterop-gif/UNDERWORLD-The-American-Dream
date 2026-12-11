# Bericht T-OW-01 – Offene Welt LA: Bezirk, Streaming, Verkehr, Fußgänger, Fahndung, Nebenjobs, HUD, Menüs

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW (Systeme getestet; Optik = generierter Blockout mit Kit-Assets, kein Rockstar-Niveau) · **Basiert auf:** PR #52 (Terrain + Vegetation)

## Was gebaut ist
- **Bezirk aus dem LA-Kit**, erzeugt mit `build_world_la.gd`, Seed `20261130`:
  - Größe: 9 × 9 Straßen, 8 × 8 Blöcke, rund 680 × 680 m.
  - **565 Gebäude** in vier Zonen: Crestmont Hills mit Villen, East Hollow mit Läden, Motels, Apartments und Tankstellen, Downtown mit Bürotürmen, Harbor mit Lagerhallen und Hangars.
  - Gehwege, Kreuzungen und Zebrastreifen.
  - Ampeln, Straßenlaternen und Strommasten, Palmen, Hydranten, Mülltonnen, Zeitungsboxen, Bushaltestellen.
  - Hinterhöfe mit Containern, Gärten bzw. Lager.
  - Farbvarianten pro Gebäude.
  - Die San-Ardo-Hügel aus T-TERR-01 mit Vegetation liegen hinter Crestmont, ringsum Randgelände.
- **Streaming:** 16 Zellen à 168 m. Asynchron geladen bleibt immer das 3 × 3-Feld um den Spieler, ohne Ladebildschirm. Jede Zelle bringt ihr eigenes Navmesh mit.
- **Verkehr:**
  - Echte Fahrzeugphysik mit fünf Karosserien.
  - Rechtsverkehr, Abbiegen und Geradeausfahren an jeder Kreuzung.
  - Ampelphasen und Bremsen vor Hindernissen.
  - Jedes Auto ist ein echtes `Vehicle`, das man klauen kann.
- **Fußgänger:**
  - Gehen ihre Blockrunde auf dem Gehweg und fliehen bei Schüssen.
  - Verschiedene Körper.
  - Erscheinen 35–110 m um den Spieler.
- **Fahndung (0–5 Sterne) und Polizei:**
  - Auslöser: Schüsse in der Nähe von Menschen, getötete Zivilisten oder Polizisten, gestohlener Streifenwagen.
  - Streifenwagen fahren über das Straßennetz zum Spieler, zwei Beamte steigen aus und greifen an.
  - Abhängen: Wer außer Sichtweite bleibt, verliert die Sterne.
- **Nebenjobs** (Design als DRAFT in `Docs/Design/SIDE_JOBS_LA.md`): Kurier ×2, Kopfgeld gegen die Cuervos, Repo. Geld wird ausgezahlt und gespeichert.
- **„Gefühle“ in der Welt:**
  - Menschen reagieren mit Stimme (als Untertitel): Angst, Erleichterung, Small Talk, Polizeirufe.
  - Jason kommentiert trocken Fahndung und Jobs.
  - Die Zeilen in `Data/World/barks.json` sind eigene Texte, zur Durchsicht.
- **HUD und Menüs:**
  - Minimap mit Straßen, Blöcken und Blips für Jobs, Ziel und Polizei.
  - Geld, Sterne, Bezirksname, Job-Timer und Untertitel.
  - Pausemenü mit Speichern, Einstellungen (Lautstärke, Maus, Sichtfeld, Grafik) und Hauptmenü.
  - Hauptmenü mit Story, Free Roam, Weiter, Einstellungen und Beenden.
  - Die Haupt-Szene bleibt vorerst M01 (TD-038 PROPOSED).

## Tests (headless, `--fixed-fps 60`)
- `test_world.gd`: **20/20 PASS.**
  - Layout: kein Gebäude ragt auf eine Straße, alle vier Zonen vorhanden.
  - Streaming: 9 Zellen am Spawn; nach 500 m kommt eine neue Zelle hinzu und eine alte verschwindet; der Spieler fällt nicht durch.
  - Verkehr: bis zu 10 Autos, Median 9,7 m/s, Spurhaltung in der Blockmitte mit Median 0,00 m und p90 0,05 m, 5 Ampelstopps.
  - Fußgänger: 18 unterwegs, 14 von 18 bewegen sich, Flucht nach einem Schuss.
  - Pause und Hauptmenü funktionieren.
- `test_world_systems.gd`: **17/17 PASS.**
  - Schuss führt zu 1 Stern, ein Streifenwagen wird geschickt und kommt näher (129 → 80 m in 8 s); Abhängen setzt auf 0 Sterne.
  - Kurier, Kopfgeld und Repo werden abgeschlossen; Summe 2.700 $, HUD stimmt.
  - 9 gesprochene Zeilen.
- **Gegenproben (jede muss rot werden):**

  | Sabotage | Ergebnis | Fehlschlagender Check |
  |---|---|---|
  | `UW_WORLD_SABOTAGE=stream` | FAIL | Streaming |
  | `UW_TRAFFIC_SABOTAGE=lights` | FAIL | 0 Ampelstopps |
  | `UW_PEDS_SABOTAGE=1` | FAIL | 0 Fußgänger |
  | `UW_WANTED_SABOTAGE=1` | FAIL | 0 Sterne, keine Polizei |
  | `UW_JOBS_SABOTAGE=1` | FAIL | 7 Checks |

- Renders (lavapipe, Forward Plus, Golden Hour): `Docs/Reports/renders_ow01/`.
  - Straßenniveau East Hollow, Luftbild, Crestmont mit Hügeln, Downtown, Harbor.
  - Werkzeug: `Tests/tools/capture_world.gd`.

## Ehrlich: Abstand zu Rockstar
- Die Stadt ist ein **systemischer Blockout aus 11 Kit-Gebäuden**: sauber, lesbar, aber repetitiv.
  - Es fehlen Landmarken, Innenräume, Hand-Set-Dressing und Decals in der Welt.
  - Es fehlen Szenario-Punkte (Raucher, Verkäufer, Telefonierer) und ein Tag-Nacht-Wechsel.
- **Verkehr:** kein Spurwechsel, keine Reaktion auf Hupen oder Sirenen. Die Polizei schießt nicht aus dem Auto und hat keine Hubschrauber.
- **Performance:** nur auf lavapipe geprüft. FPS auf einer GPU sind ungemessen (E-5).
- Methodik und Quellen zur Arbeitsweise von Rockstar: `Docs/Research/ROCKSTAR_PRODUCTION_METHOD.md`.
