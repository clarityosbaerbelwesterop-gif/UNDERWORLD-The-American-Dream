# Bericht T-OW-09 – Wasted / Busted: Krankenhaus, Polizeiwache, Respawn

**Autor:** Claude Code · **Datum:** 2026-12-01 · **Status:** READY FOR REVIEW · **Basiert auf:** #65

## Problem
Starb Jason im Freispiel, also außerhalb einer Story-Mission, blieb er für immer tot auf der Straße liegen. Eine Festnahme gab es nicht. Zum Kern-Loop eines Open-World-Crime-Spiels gehört beides.

## Was
- **`RespawnSystem`** (`Scripts/world/respawn_system.gd`). WorldRoot legt es selbst an, die gebauten Welt-Roots brauchen keinen Neubau.
- **WASTED**, Tod zu Fuß oder am Steuer:
  1. Zeitlupe (0,45 × für 3,4 s Echtzeit), so dass der 1,5-s-Todesclip zu Ende spielt; das Bild entsättigt (Environment-Adjustment, die LUT bleibt).
  2. Großer roter Titel, das HUD tritt zurück, Abblende.
  3. Jason steht vor dem Krankenhaus, geheilt. Krankenhausrechnung $100, Wanted-Level gelöscht. Sitzt er im Auto, wird er herausgesetzt.
- **BUSTED:**
  - Bedingung: 1–2 Sterne, Jason zu Fuß, langsamer als 2,5 m/s und ein Polizist 1,6 s lang näher als 2,2 m.
  - Ablauf wie bei WASTED. Danach steht Jason vor der Polizeiwache, die Kaution kostet $250.
  - **Festnahme-Modus der Polizei** (`NPCController.arrest_mode`): Bei 1–2 Sternen gehen die Beamten auf Jason zu, statt zu schießen. Bedingung ist, dass er nicht zielt und seit 5 s nicht geschossen hat. Sonst kämpfen sie wie bisher.
- **Nebenjobs** scheitern mit („You died.“ / „Busted.“).
- **Story-Missionen** behalten ihren eigenen Checkpoint-Neustart. Das Respawn-System greift dort nicht ein.
- **Minimap:** Krankenhaus als rotes Feld mit weißem Kreuz, Wache als blaues Feld.
- **HUD:** `WorldHUD.show_title` / `fade_to` / `set_hud_hidden`. Der Kinomodus aus T-OW-08 nutzt dasselbe Ausblenden.

## Tests
- `test_respawn.gd` **16/16:**
  - WASTED zu Fuß: Zeitlupe, Krankenhaus, Rechnung, Wanted 0, Einblendung zurück.
  - WASTED am Steuer: aus dem Auto heraus.
  - BUSTED durch einen Beamten im Festnahme-Modus: kein Schaden, Wache, Kaution, der Nebenjob scheitert.
  - Tod in der Story-Mission: Checkpoint statt Krankenhaus.
- Gegenprobe `UW_RESPAWN_SABOTAGE=1`: FAIL, Jason bleibt tot.
- Bilder aus der Engine (lavapipe): `renders_ow09/wasted.jpg`, `busted.jpg`, `hospital_exit.jpg` (`Tests/tools/capture_wasted.gd`).

## Ehrlich offen
- **Keine Gebäude:** Krankenhaus und Wache sind Gehweg-Punkte vor bestehenden Kit-Gebäuden. Es gibt kein Krankenhaus- oder Wachen-Modell und kein Schild.
- **Keine Animationen** für Hände-hoch oder Handschellen.
- Waffen und Munition bleiben bei Tod und Festnahme erhalten (GTA nimmt sie teils weg). Das ist eine Owner-Entscheidung.
- Die NY-Positionen nutzen dieselbe Rasterformel. Sie liegen auf Gehwegen, sind aber nicht eigens getestet.
