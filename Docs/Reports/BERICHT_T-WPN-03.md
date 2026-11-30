# Bericht T-WPN-03 (Teil 1) – Waffen-Hero-Pass: Revolver + Grundfehler aller Waffen

**Autor:** Claude Code · **Datum:** 2026-11-25 · **Status:** READY FOR REVIEW (Hero v1, nicht PRODUCTION-READY)

## 1. Anlass
Die Eigentümerin hat Referenzbilder aus GTA VI geschickt: gravierte Revolver und Pistolen, Goldakzente, zweifarbige Finishes. Ziel ist dieses **Niveau**, die Designs bleiben **eigene**. Die Motive (Palme, Rose, „Sua Sponte“) übernehme ich bewusst nicht.

## 2. Drei Grundfehler, die alle Waffen seit T-WPN-01 hatten (behoben)
| Befund | Ursache | Lösung |
|---|---|---|
| Hahn und Abzug wirkten in Godot verzerrt bzw. schräg | Starre Teile hingen per Armature-Modifier (Skinning) am Rig. `export_apply` buk die aktive Feuer-Pose ins Mesh, gebunden wurde gegen die Ruhepose. | **Bone-Parenting** statt Skinning; Godot erzeugt daraus `BoneAttachment3D`. Alle Bones zeigen entlang +Y (Bone-Raum = Welt, Rotation angewendet). Export auf Frame 0. |
| Polierter Stahl renderte **schwarz**, in Godot und in Cycles | Der Scan „metal_plate“ ist dunkel. Albedo 0,62 × Scan ergab Metall-F0 von etwa 0,1. | `steel_bright` mit flacher Albedo 0,80 und Rauheit 0,20 |
| **Riffelblech-Muster** auf Läufen und Klingen | Die Normal-Map von „metal_plate“ ist ein Tränenblech | Normal-Map für `steel_bright` und `gunmetal` aus; Brünierung leicht angehoben (0,17 → 0,22) |

## 3. Revolver als Hero v1 (`WPN_Revolver_01`, eigenes Design)
- **Geometrie:**
  - glatte Catmull-Rom-Umrisse für Rahmen, Griff, Hahn und Abzug
  - 6"-Lauf mit **Lüftungsschiene** (8 Schlitze), vollem **Unterzug** und versenkter Mündungskrone
  - **kannelierte Trommel** mit 6 Kammern
  - Kimme, Korn mit rotem Einsatz
  - Goldschrauben, Trommelriegel, Griff-Medaillons
- **Materialien:** neu generiert im Kit (`gen:scroll`, `gen:scroll_grip`).
  - **Gravierter Edelstahl** (Rankenwerk als Normal-, Rauheits- und Albedo-Map).
  - **Ebenholz mit eingelegten Goldranken**, eigene Metallic-Map: Das Gold ist metallisch, das Holz nicht.
- **Budget:** 4 204 Dreiecke (von 8 000), 6 Materialien. Rig-Vertrag, Teile und Animationen sind unverändert. Release-Gate PASS.
- **Bilder:**
  - `Docs/Reports/renders_wpn03/WPN_Revolver_01_hero_v1.jpg` (Cycles und Godot Forward Plus)
  - `Docs/Reports/renders_wpn03/weapons_after_rigfix.jpg`

## 4. Tests
- Release-Gate: alle 9 Generator-Waffen PASS.
- `test_combat_db`, `test_weapon`, `test_fx` grün. Der neue Aufbau mit `BoneAttachment3D` bricht nichts.

## 5. Ehrlich: Abstand zur Referenz
- **Der Revolver ist ein deutlicher Sprung, aber kein GTA-VI-Niveau.**
  - Der Griff ist zu klobig, der Hahnsporn hornartig.
  - Es fehlen Mikrodetails: Fasen, Kanten der Kanneluren, Schrauben, Abnutzung an den Kanten.
  - Es fehlen Sculpt und Bake (High-Poly → Normal-Map) sowie ein Hand-Texturing-Pass.
- **Die übrigen Langwaffen** (MP, Gewehr, Schrotflinte, Scharfschütze) sind weiter dunkle Blockouts. Ihr Hero-Pass folgt einzeln.
- **KI-Werkzeuge:**
  - **TRELLIS und FLUX:** CPU-Schritte erreichbar, der GPU-Schritt wird anonym abgelehnt. Nötig ist, dass die Eigentümerin Gradio-Spaces in den Hugging-Face-MCP-Einstellungen aktiviert.
  - **Meshy:** Das Schlüssel-Formular wurde abgelehnt. Der Schlüssel kann in den Umgebungs-Einstellungen hinterlegt werden.

## 6. Teil 2 (2026-11-30): Hero-Bake für jedes Asset (Pipeline)
- **Neu: `Tools/underworld_pipeline/bake/hero_bake.py`.** Die Methode der Pistole (T-ART-05) gibt es jetzt generisch für jeden Generator.
  - Aus dem Low-Poly entsteht eine High-Poly-Kopie mit runden Fasen und Normalen nach Flächengewicht.
  - Alle Teile bekommen einen gemeinsamen Atlas.
  - Cycles-Bake für Grundfarbe, Rauheit und Metallic mit **Kantenabnutzung** (Krümmung aus dem Bevel-Node mal Noise): Metall poliert, Holz und Polymer werden heller, Lack platzt bis aufs Metall ab (`uw_wear = "chip"`). Dazu Normal-Map (Fasen plus Material-Normalen) und AO mit Kavitäts-Abdunklung.
  - Ergebnis ist **ein Material** `M_<Name>` mit D/N/ORM. Gebacken wird in 2048², ausgeliefert in 1024² (TD-036).
- `build-weapons` backt jede Waffe (Ausnahme: Molotow, Glas braucht Alpha).
  - Abschalten mit `UWP_HERO_BAKE=0`.
  - Schneller Testlauf mit `UWP_HERO_FAST=1` (256 px).
  - Dauer: etwa 2 min pro Waffe auf 4 Kernen.
- **Neu: `bake/product_render.py`.** Automatisch gerahmte Cycles-Review-Renders (4 Ansichten plus Kontaktbogen) für jede `.blend`.
- **Release-Gate:** 9/9 PASS. Ein Befund dabei: Das Verschweißen sich berührender Schalen erzeugte NON_MANIFOLD am Revolverlauf; deshalb wird das Game-Mesh nicht verschweißt.
- Bilder:
  - `Docs/Reports/renders_wpn03/weapons_hero_bake_sheet.jpg`
  - `Docs/Reports/renders_wpn03/WPN_Revolver_01_hero_bake.jpg`
- **Ehrlich:** Der Bake hebt die Materialqualität, ersetzt aber kein Modelling.
  - MP, Karabiner, Schrotflinte, Scharfschützengewehr, Messer und Granate sind weiterhin **Blockouts** mit 150–930 Dreiecken; die Pistole hat 5.814.
  - Der Revolver-Griff ist zu paddelförmig.
  - Folgeaufgabe **T-WPN-04**: Langwaffen neu modellieren (Profile, Schienen, Handschutz, Magazine, Mündungen) auf Pistolen-Niveau.
