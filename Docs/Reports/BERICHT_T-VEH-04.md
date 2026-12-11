# Bericht T-VEH-04 – Fahrzeug-Hero-Pass der Profil-Autos (Polizei, Taxi, Muscle Car, Pickup, Van)

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW · **Basis:** `main` (unabhängig von #52–#57)

## Vorher → nachher
- **Vorher** (`renders_veh04/before_police_taxi.jpg`):
  - Karosserie aus 9 Stationen × 8 Punkten.
  - Die Türen waren aufgesetzte Platten, die Räder standen vor einer flachen Flanke.
  - Lichter waren nur umgefärbte Flächen der Front.
- **Nachher** (`after_*.jpg`), neues Modul `vehicles/body_hero.py`; Profildaten und Fahrzeugvertrag bleiben unverändert:
  - Stationen per Catmull-Rom ×4 verdichtet, ein Querschnitt mit 16 Punkten (Schweller, Flanke, Schulter, Gürtellinie), eine Subdivision.
  - **Echte Radläufe:** Querschnittspunkte im Radbogen weichen hinter den Reifen zurück.
  - **Bündige Türen:** Die Haut wird von der Karosserie selbst abgetastet (4 mm darüber, 28 mm dick); nur die Spaltlinien sind zu sehen. Die Scharnier-Ursprünge bleiben (`vehicle.gd`).
  - **Details:**
    - Doppelscheinwerfer mit Chromring und Glas;
    - Blinker;
    - Rückleuchten-Einheit mit Chromrahmen, rotem Glas und Rückfahrlicht;
    - Grill mit Chromrahmen und Lamellen;
    - Kennzeichen vorn und hinten, fiktiv („UW ####“);
    - Spiegel, Seitenschutzleisten, Auspuffendrohr.
- `VH_Sedan_01` (Bot 2, T-ART-04) ist **nicht** angefasst.

## Tests
- Release-Gate: 5/5 PASS. Behobene Befunde:
  - lose Dach-Mittelpunkte über dem offenen Cockpit;
  - Fasen breiter als das Teil (entartete Flächen);
  - Materialbudget 14 (Blinker und Spiegelglas teilen sich vorhandene Materialien).
- `test_vehicle_fleet` 41, `test_vehicle` 94, `test_level` 32, `test_decals` 13 Checks: alle PASS, 0 Fehler.

## Ehrlich offen
- Das Greenhouse ist noch grob: dünne Säulen, das offene Cockpit ist bewusst so (T-VEH-02). Dach und Säulen brauchen einen eigenen Pass.
- Haube und Kofferraum sind noch Platten.
- Die Seiten-Lackierung (Livery) von Van und Polizei verschwindet teilweise hinter der neuen Türhaut.
- Kein Hero-Bake mit Kantenabnutzung, weil Lack (Klarlack) und Glas als eigene Materialien bleiben müssen (MaterialPass).

## Nachtrag T-VEH-05 (2026-11-30): Säulen, Haube und Kofferraum
- **A-, B- und C-Säulen als echte Pfosten** in Wagenfarbe. Das Greenhouse war zuvor Glas von der Gürtellinie bis zum Dach.
- **Haube und Kofferraum** sind Deckel, die die Oberkante der Karosserie abtasten (`body_hero.lid_skin`/`top_z`). Sie sitzen bündig, nur die Fugen sind zu sehen. Die Scharnier-Ursprünge bleiben (Haube hinten, Kofferraum vorn).
- Release-Gate 5/5; `test_vehicle_fleet` und `test_vehicle` PASS. Bild: `renders_veh04/after_v2_pillars_lids.jpg`.
