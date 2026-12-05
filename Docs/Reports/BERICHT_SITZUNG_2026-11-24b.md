# Sitzungsbericht 2026-11-24 (zweite Hälfte) – Modellieren, Grafik-Pass, Kapitel 2 beginnt

**Autor:** Claude Code · **Auftrag:** „alles modellieren … LA und New York für die Missionen … Animationen … dann Shader und Grafik drüber … Rockstar-Niveau“ (Eigentümerin, 2026-11-24, mit Waffen- und Grafik-Referenzbildern).

## 1. Gelandet (PR, jeweils frisches Gate + grüne CI)
| PR | Task | Was man sieht |
|---|---|---|
| #35 | T-LVL-02 | M01 mit Kit-Gebäuden, Straßenmöbeln, echten geparkten Autos. Dach-Schütze B-007 gelöst. |
| #36 | T-QA-02 | CI bleibt nicht mehr am apt-Mirror hängen. |
| #37 | T-ANIM-02 | **Sitz-Clips:** Jason sitzt am Steuer, Marco auf dem Beifahrersitz (B-011). |
| #38 | T-VEH-02 | **Innenräume** (Sitze, Lenkrad, Armaturen) und **durchsichtiges Glas** an allen 6 Autos. Die Insassen sind von außen sichtbar. |
| #39 | T-LOOK-02 | **AgX**, SSIL, **Kapitel-Grading** (LA golden, NY stahlblau), Klarlack-Lack, Haut-SSS, Stoffglanz, Nässe. |
| #40 | T-DECAL-01 | **137 Decals** in M01: Risse, Gullis, Öl, Graffiti erfundener Crews, Müll, Schmutz. **Texturierte, sonnengebleichte Straßen** statt flacher Graustufen. |
| #41 (offen) | T-NY-01 | **New York, Welle 1:** Brownstone, Mietshaus, Bodega, Bank (Bankraub), U-Bahn-Eingang. NY-Look-Dev-Straße bei Bewölkung und in der nassen Nacht. |
| folgend | T-VEH-03 | **Kleinflugzeug** (Ankunft / Flucht) und **Motorrad**. Alle P5-Fahrzeuge sind damit gebaut. |
| folgend | T-TERR-01 | **Terrain-Generator**, San-Ardo-Hügel, Splat-Shader, exakte Heightfield-Kollision. |
| folgend | T-VEG-01 | **Vegetation** (Chaparral, Eiche) mit Streuung über das Terrain. |

Katalog: **109 Einträge**, davon 101 WIP. Offen sind nur noch Trim-Sheets und die Animationssets, die an E-3 hängen.

## 2. Ehrlich: Abstand zu Rockstar
- **Kein Asset ist PRODUCTION-READY.** Alles ist Blockout+ bzw. WIP: generiert, getestet und in der Engine aufgenommen, aber ohne Sculpt, Bake, Hand-Texturing und Review ≥ 4.
- **Waffen auf dem Niveau der Referenzbilder** (gravierte Griffschalen, zweifarbige Verschlüsse, Goldakzente) sind **noch nicht gemacht**.
  - Das ist der nächste Hero-Pass.
  - Der Plan: Gravur- und Muster-Normalmaps aus dem Generator, Material-Zonen, Kantenabnutzung.
  - Die Designs bleiben eigene. Die GTA-Motive selbst übernehme ich nicht, das wäre ein Rechtsrisiko.
- **Der Grafik-Pass allein macht keinen AAA-Look.** Das zeigen die Vorher/Nachher-Bilder. Der große Sprung kam durch Oberflächen: texturierte Straßen, Decals, Innenräume. Es fehlen weiter:
  - Kantenabnutzung an Gebäuden
  - Interior-Mapping in Fenstern
  - Alpha-Blattwerk
  - dichtere Vegetation mit LOD/Impostoren
- **Animation:** Die Sitzposen sind gekeyframt. Deckung, Nahkampf, Mocap-Fortbewegung und Boss-Angriffe warten weiter auf **E-3 (Animationsquelle)**.
- **Kapitel 2** hat Gebäude und Look, aber **noch kein spielbares Level**.
- **Ohne GPU** gibt es keine Aussage zu FPS, SSR, Volumen-Nebel oder Shader-Kosten.

## 3. Nächste Schritte (Vorschlag)
1. **Waffen-Hero-Pass** auf Referenzniveau (eigene Designs).
2. **Brooklyn-Level** aus dem NY-Set: Straßenraster, Navmesh, Anker für die Missionen Ankunft und Brooklyn.
3. **Vegetation:** Alpha-Blattkarten, LOD bzw. Impostoren, Dichte.
4. **P7-Mechaniken:** Granate/Molotow, Waffenwechsel, Nahkampf, Boss-Phasen, Flugzeug und Motorrad fahrbar.

## 4. Entscheidungen der Eigentümerin (weiter offen)
- **E-3:** Animationsquelle.
- **E-8:** Gewaltdarstellung.
- **TD-025 bis TD-034:** Annahme.
- **E-5:** GPU-Hardware für die echte Abnahme.
