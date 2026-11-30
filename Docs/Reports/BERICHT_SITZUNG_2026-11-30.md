# Sitzungsbericht 2026-11-30 (Claude Code)

## Auftrag (Eigentümerin)
- Skills installieren, Überblick über das Repo verschaffen, recherchieren, wie Rockstar arbeitet.
- Danach das Spiel bis zur Alpha bauen: alle Assets auf dem Niveau der Pistole, offene Welt, Nebenaufgaben, Schauplätze, Level, testen und polieren.
- Vorgabe aus `/advisor`: Assets, die nicht gut aussehen, am Ende überarbeiten, also wenn alles gebaut ist und bevor Shader & Co. kommen.

## Erledigt (alle als PR offen; Bot 1 merged; MERGE-FREIGABE: NEIN)
| PR | Task | Inhalt | Beweis |
|---|---|---|---|
| #52 | T-TERR-01 / T-VEG-01 | Terrain-Tiles (San Ardo) und Vegetation, aus der Vorsitzung auf den aktuellen `main` gebracht | RUN_ALL PASS |
| #53 | T-WPN-03 | Hero-Bake für jeden Generator (Pistolen-Methode); Revolver v1 | Gate 9/9, RUN_ALL PASS |
| #55 | T-WPN-04 | Langwaffen neu modelliert: Karabiner, MP, Schrotflinte, Repetierer | Gate 4/4, Waffentests, RUN_ALL PASS |
| #54 | T-OW-01 | Offene Welt LA: 565 Gebäude, Streaming, Verkehr, Fußgänger, Fahndung, Nebenjobs, Minimap, Menüs, Reaktionen der Passanten | 20 + 17 Checks, 5 Gegenproben, RUN_ALL PASS |
| #56 | T-OW-02 | Kapitel 1 als Story-Kette: Arrival, The Route, Dead-Drop-Übergabe, The Raid | 21 Checks, RUN_ALL PASS |
| #57 | T-OW-03 | Flugzeug und M05 „Wings“, Brooklyn (801 Gebäude), Taxi-Schicht, M06 | 8 + 28 + 21 Checks, RUN_ALL PASS |
| #58 | T-OW-04 | Kapitel 2, Stationen 7–9: Brooklyn, Production, The Bank Job; Fix schlafende Story-Gegner | 37 + 29 Checks, RUN_ALL PASS |
| #60 | T-OW-05 | Kapitel 2, Stationen 10–16: Farm bis „Vier Jahre später“, die Story ist bis THE END spielbar | 22 Checks, RUN_ALL PASS |
| (neu) | T-OW-06 | Tag-und-Nacht-Zyklus mit Straßenlaternen und Uhr | 8 Checks |
| #59 | T-VEH-04 | Fahrzeug-Hero-Pass: Polizei, Taxi, Muscle Car, Pickup, Van | Gate 5/5, Fahrzeugtests, RUN_ALL PASS |
| (neu) | T-WPN-05 | Messer und Granate neu, polierter Stahl ohne Scan-Muster | Gate 9/9, Waffentests |

**Merge-Reihenfolge:**
- Waffen: #52 → #53 → #55 → T-WPN-05.
- Welt und Story: #52 → #54 → #56 → #57 → #58 → #60 → T-OW-06.
- #59 (Fahrzeuge) ist unabhängig.

## Skills
- arjun988/blender-skills @904f095: 94 Skills, nur Markdown.
- opengamehq/opengame @70cdbf4: 17 Handwerks-Skills, ohne Helfer-Skripte.
- Beide in diesem Container neu installiert, so wie Bot 1 sie geprüft hat (`Docs/SKILLS_AND_TOOLS.md`). Es lief kein Installer, kein MCP und kein npx.

## Rockstar-Recherche
`Docs/Research/ROCKSTAR_PRODUCTION_METHOD.md`:
- Karte zuerst, echte Referenzen werden fiktionalisiert.
- Eine handgebaute Welt statt prozeduraler Endprodukte; systemisches Umgebungsleben.
- Iteration auf das Spielgefühl, Kunst und Code im Dauergespräch.
- Konsequenz für unsere Arbeitsreihenfolge: Karte und Systeme, dann Missionsanker, dann Hero-Assets dort, wo der Spieler am meisten hinschaut, dann Szenario-Leben, zuletzt Polish.

## Ehrlich: Wo das Spiel steht
- **Spielbar (headless getestet):**
  - Die ganze Geschichte als Missionskette: LA, Kapitel 1 (inklusive M01-Level), und Brooklyn, Kapitel 2, bis „THE END“.
  - Zwei offene Welten mit Tag und Nacht.
  - Taxi-Schicht, 6 Nebenjobs, Fahndung, Menüs.
- **Kein Rockstar-Niveau:**
  - Die Welten sind Kit-Blockouts mit sich wiederholenden Gebäuden.
  - Die Figuren sind WIP/REJECT (Gesichter, Haare, Kleidung).
  - Animationen: etwa 21 geteilte Clips (Rockstar: Zehntausende).
  - Keine Zwischensequenzen mit Kamera, keine Sprachausgabe, keine Innenräume.
- **Nicht auf einer GPU gespielt.** Alle Bilder kommen von lavapipe; FPS und Spielgefühl sind unbestätigt (E-5).
- **Noch nicht gebaut:** Queens, Bronx, Manhattan, Staten Island, Hochbahn, Brücken, Innenräume; keine Inszenierung (Kameras, Sprachausgabe).

## Entscheidungen der Eigentümerin (offen)
- **TD-038:** Hauptmenü als Startszene (statt M01).
- Missionsdesigns M00–M16: alles DRAFT (Dialoge, Belohnungen, Namen, Sams Schicksal, Familie im Epilog).
- Euro oder Dollar in NY.
- Was mit Marco nach Kapitel 1 passiert.
- E-3 (Animationsquelle) und E-5 (GPU) sind weiter offen.

## Nächste Schritte (Vorschlag)
1. Figuren (Bot 2): Jason, Sam, Marco, Whitlock und die Bosse auf Pistolen-Niveau. Das ist jetzt der größte sichtbare Abstand.
2. Inszenierung: Kamera-Zwischensequenzen für die Schlüsselszenen (Sam am Hangar, Razzia, Enthüllung, Finale).
3. Überarbeitungs-Pass:
   - Greenhouse, Haube und Kofferraum der Autos;
   - Landmarken pro Bezirk;
   - Szenario-Punkte;
   - Wetter.
