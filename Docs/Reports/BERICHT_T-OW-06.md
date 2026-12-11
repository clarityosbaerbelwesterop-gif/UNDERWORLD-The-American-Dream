# Bericht T-OW-06 – Tag-und-Nacht-Zyklus in der offenen Welt

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW · **Basiert auf:** #60

## Was
- **`TimeOfDay`** (`Scripts/world/time_of_day.gd`): Ein Spieltag dauert 24 echte Minuten. Gemischt wird zwischen den kalibrierten Presets (T-LOOK-01/02):
  - **LA:** Nacht → Morgendämmerung (Golden Hour) → Mittag → Golden Hour → Nacht.
  - **NY:** Nacht → bedeckter Tag → Nacht.
  - Die Sonne wandert von Ost über Süd nach West; Höhe, Farbe und Energie werden interpoliert.
  - Ambient, Belichtung und Nebel werden interpoliert; die gegradete Umgebung (Kapitel-LUT) wechselt jeweils in der Mitte eines Übergangs.
- **Nachtbeleuchtung:** Ein Pool von 14 OmniLights sitzt auf den Straßenlaternen um den Spieler, über den Szenenpfad der Kit-Instanzen erkannt. Er geht in der Dämmerung an und morgens aus.
- **HUD:** Uhr unter Geld und Sternen.
- **Start:** LA um 17:36 (kurz vor der Golden Hour), NY um 13:00.

## Tests
- `test_time_of_day.gd`: **8/8 PASS.**
  - Uhr läuft.
  - Mittagssonne 62°, Abendsonne im Westen, Nacht mit gegradeter Umgebung.
  - 14 Laternen nachts, 0 am Tag.
  - HUD zeigt die Uhrzeit.
- Gegenprobe `UW_TOD_SABOTAGE=1` (Uhr steht): FAIL, wie vorgesehen.
- Renders derselben Straße um 12:00, 18:36 und 22:30: `Docs/Reports/renders_ow06/` (lavapipe).

## Ehrlich offen
- Kein Wetter (Regen-FX gibt es, ist aber nicht an das Wetter gekoppelt).
- Keine Scheinwerfer an den Autos, keine leuchtenden Fenster.
- Story-Missionen setzen keine Uhrzeit, M01 bleibt Golden Hour.
- Die Interpolation zwischen zwei Himmeln ist ein Sprung in der Mitte des Übergangs, keine echte Mischung der Sky-Materialien.
