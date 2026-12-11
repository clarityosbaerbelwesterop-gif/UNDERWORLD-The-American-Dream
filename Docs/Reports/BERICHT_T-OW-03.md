# Bericht T-OW-03 – Kapitelübergang: M05 „Wings“ (Flugzeug) → Brooklyn (Kapitel 2, Taxi, M06)

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW · **Basiert auf:** #56

## Was
- **`Aircraft`** (`Scripts/vehicle/aircraft.gd`): Arcade-Flugmodell für `VH_Plane_Small_01`.
  - Schub spult hoch; Bugradlenkung am Boden; Rotation bei 30 m/s.
  - In der Luft fliegt das Flugzeug entlang der Nase; Schräglage führt in die Kurve; Strömungsabriss unter 22 m/s.
  - Absturz bei Aufprall mit mehr als 14 m/s.
  - Steuerung: Sprint und Ducken für Schub, W/S für die Nase, A/D zum Rollen.
  - Ein- und Aussteigen wie beim Auto; der `PlayerController` ist unverändert.
- **M05 „Wings“:**
  - Flugzeug auf der Hafen-Randstraße (660 m Piste), der Verkehr ruht.
  - Ziele: einsteigen, abheben (über 40 m), nach Osten fliegen.
  - Danach „CHAPTER 1 COMPLETE“ und der Szenenwechsel nach New York.
- **Mehrere Städte auf einem Raster:**
  - `WorldLayout.city` mit Pfaden, Zonen und Daten pro Stadt.
  - `WorldRoot.city` und ein eigener Speicherstand `world_ny`.
  - Builder: `UW_WORLD_CITY=NY`.
  - HUD: Bezirksnamen und Kartenfarben pro Stadt.
- **Brooklyn:**
  - 801 Gebäude: 394 Brownstones in Reihen, 232 Mietskasernen, Bodegas, Bank, Bürotürme.
  - U-Bahn-Eingänge, Eichen als Straßenbäume, Taxis.
  - `ny_overcast` mit kaltem Stahl-Grade.
- **Taxi-Nebenjob** (Kanon Kapitel 2):
  - Fahrgäste am Gehweg abholen und ans Ziel bringen, Bezahlung plus Trinkgeld, 3 Fahrten pro Schicht.
  - Dazu der Kurierjob „Bodega Run“.
- **M06 „New York“:** Zimmer bezahlen, dann die Taxigarage finden. Designs als DRAFT: `Docs/Missions/CH2_WORLD_DRAFT.md`.
- **Robustheit:**
  - Der Streamer hält alle Kit-Assets im Cache und lädt eine Zelle gleichzeitig. Vorher scheiterte sporadisch das parallele Laden derselben `.glb`.
  - `MissionManager` akzeptiert das Fahrzeug, in dem der Spieler sitzt, für Zielzonen (gestohlenes Auto, Flugzeug).

## Tests
- `test_aircraft.gd`: **8/8 PASS.** Gegenprobe `UW_AIR_SABOTAGE=1` (toter Höhenruder): FAIL, wie vorgesehen.
- `test_story_world.gd`: **28/28 PASS.** Kapitel 1 komplett, von Arrival bis zum Flug.
- `test_world_ny.gd`: **21/21 PASS.** Zonen, Streaming, NY-Look, M06, eine volle Taxi-Schicht.
- `test_world` 20/20 weiter grün.
- Gelegentlich erscheint beim Beenden die Warnung „1 ObjectDB instance leaked“. Sie ist nicht reproduzierbar (mit `--verbose` sauber) und bricht das Gate nicht. Offen.
- Renders Brooklyn (lavapipe): `Docs/Reports/renders_ow03/`.

## Ehrlich offen
- Das Flugmodell ist Arcade: keine Landung als Ziel, kein Cockpit, keine Flughafen-Assets.
- Der Flug nach NY ist ein Szenenwechsel, kein Streckenflug.
- Brooklyn ist ein Kit-Blockout. Es fehlen die Hochbahn, Brücken, Wasser (East River) und Innenräume.
- Die Eichen wirken als Straßenbäume zu schirmförmig.
