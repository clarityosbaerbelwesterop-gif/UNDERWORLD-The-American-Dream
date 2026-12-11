# Bericht T-OW-08 – Dialogkameras: Two-Shots mit Kinobalken

**Autor:** Claude Code · **Datum:** 2026-12-01 · **Status:** READY FOR REVIEW · **Basiert auf:** #63

## Was
- **`StoryMissions.start_dialogue_cam(npc)`**
  - Bei Gesprächen mit Story-Figuren schneidet das Spiel auf eine eigene Kamera: einen Two-Shot im Profil, FOV 45, leicht über Jasons Schulter zum Sprecher versetzt.
  - Jason und der Sprecher drehen sich zueinander. Jason springt mit dem Schnitt, die NPC dreht sich über die neue Methode `NPCController.face_toward()`.
- **Kinomodus im HUD** (`WorldHUD.set_letterbox`)
  - Schwarze Balken oben und unten.
  - Das Kampf-HUD (Fadenkreuz, Munition, Leben) und die Welt-Anzeigen (Geld, Sterne, Uhr, Karte, Ziel) treten zurück, nur die Untertitel bleiben.
  - Danach kommt alles in seinem vorherigen Zustand zurück.
- **Eingabe:** Während des Gesprächs ist die Spielersteuerung pausiert. Danach geht die Kamera zurück an die Spielkamera bzw. die Verfolgerkamera des Autos.
- **Daten:** Ziele mit `"cam_on": "<NPC>"` in den Missions-JSONs.
  - Kapitel 1: Sam, Buyer, Contact.
  - Kapitel 2: Sam, Dre, Landlord, Crew_A, Partner, Patron, Lieutenant, Whitlock.

## Tests
- `test_story_world.gd` **31/31**, darunter:
  - „Sam's welcome plays as a two-shot with cinema bars, input paused“
  - „after the dialogue the game camera and input are back“
- `test_world_ny.gd` 37/37 und `test_story_ny_finale.gd` 22/22: Die NY-Kette mit Dialogkameras läuft durch.
- Bild aus der Engine (lavapipe): `renders_ow08/M00_Sam_twoshot.png` (`Tests/tools/capture_dialogue.gd`).

## Ehrlich offen
- **Keine echten Zwischensequenzen:**
  - kein Schuss/Gegenschuss;
  - keine Lippen- oder Gesichtsanimation, keine Gesten-Clips;
  - keine Vertonung, nur Untertitel.
- Jason hält im Gespräch die Waffe in der Hand. Es fehlt ein automatisches Holstern.
- Die Bewertung der Bildwirkung ist nur auf lavapipe möglich (keine GPU).
