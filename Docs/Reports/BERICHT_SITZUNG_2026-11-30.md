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
| (neu) | T-OW-03 | Flugzeug und M05 „Wings“, Brooklyn (801 Gebäude), Taxi-Schicht, M06 | 8 + 28 + 21 Checks |
| (neu) | T-OW-04 | Kapitel 2, Stationen 7–9: Brooklyn, Production, The Bank Job | 37 Checks |

**Merge-Reihenfolge:** #52 → #53 → #55 und #52 → #54 → #56 → T-OW-03 → T-OW-04.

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
  - LA als offene Welt mit Kapitel 1 komplett: Ankunft bis Flug nach NY, inklusive des bestehenden Levels M01.
  - Brooklyn mit Kapitel 2 bis zum Bankraub (Station 9).
  - Taxi-Job, 6 Nebenjobs, Fahndung, Menüs.
- **Kein Rockstar-Niveau:**
  - Die Welten sind Kit-Blockouts mit sich wiederholenden Gebäuden.
  - Die Figuren sind WIP/REJECT (Gesichter, Haare, Kleidung).
  - Animationen: etwa 21 geteilte Clips (Rockstar: Zehntausende).
  - Keine Zwischensequenzen mit Kamera, keine Sprachausgabe, keine Innenräume.
- **Nicht auf einer GPU gespielt.** Alle Bilder kommen von lavapipe; FPS und Spielgefühl sind unbestätigt (E-5).
- **Noch nicht gebaut:** Kapitel-2-Stationen 10–16, Queens, Bronx, Manhattan, Staten Island, Hochbahn und Brücken.

## Entscheidungen der Eigentümerin (offen)
- **TD-038:** Hauptmenü als Startszene (statt M01).
- Missionsdesigns M00–M09: alles DRAFT (Dialoge, Belohnungen, Namen).
- Euro oder Dollar in NY.
- Was mit Marco nach Kapitel 1 passiert.
- E-3 (Animationsquelle) und E-5 (GPU) sind weiter offen.

## Nächste Schritte (Vorschlag)
1. Stationen 10–16 als Missionen (Farm, Rache, Entführung, Gold-Depot, Enthüllung, Finale, Epilog).
2. Der Überarbeitungs-Pass laut deiner Vorgabe:
   - Fahrzeuge per Hero-Bake (mit Lack- und Glas-Regeln);
   - Messer, Granate, Baseballschläger;
   - Landmarken pro Bezirk;
   - Szenario-Punkte.
3. Bot 2 bzw. Figuren: Jason, Sam, Marco auf Pistolen-Niveau. Das ist der größte sichtbare Abstand.
