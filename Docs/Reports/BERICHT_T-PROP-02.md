# Bericht T-PROP-02 – Hero-Bake für Requisiten (Pistolen-Methode auf 21 Props)

**Stand:** 2026-12-11 · **Branch:** `claude/t-prop-02-hero-bake` · **Status:** WIP / zur Prüfung (Bot 1 merged).
Kein Asset ist damit PRODUCTION-READY: Das Quality-Gate verlangt eine unabhängige 0–5-Bewertung (≥ 4)
und eine Phase-8-Aufnahme je Asset. Beides fehlt noch.

## Kurzfassung

Die 21 meistgesehenen Requisiten bekommen dieselbe Behandlung wie die Pistole (T-WPN-03):
- Hochpoly-Kopie mit Kantenfase.
- Bake auf das Low-Poly-Modell: Albedo, Normal, Rauheit, Metall, AO.
- Kantenabrieb, dazu Lack, der an Stahlkanten zum blanken Metall abplatzt.
- Ergebnis: **ein** D/N/ORM-Satz pro Prop.

Leuchtende Teile (Ampellinsen, Lampen) und Text-Etiketten behalten ihr eigenes Material: Ein gebackener
Atlas kann nicht leuchten, und Schrift soll scharf bleiben.

Die 21 Props:
- **Straße LA:** Ampel, Hydrant, Mülleimer, Bushaltestelle, Container, Telefonsäule, Zeitungsbox,
  Parkuhr, Straßenschild.
- **Beute:** Geldbündel, Handy, Goldbarren, Drogenpaket, Sporttasche.
- **Ausrüstung:** Fass, Palette, Werkzeugkiste, Werkbank, Weste leicht, Weste schwer, Helm.

## Fünf Fehler im Werkzeug, gefunden und behoben

Jeder dieser Fehler ließ Assets still kaputtgehen. Die Exportprüfung zeigte nur einen Teil davon.

| # | Wirkung | Ursache | Behebung |
|---|---|---|---|
| 1 | Etiketten und Ampellinsen nach dem Bake **leer**: Slot da, Text weg | `materials.clear()` setzt jede Fläche auf Slot 0 | Materialindex pro Fläche sichern und wiederherstellen (`hero_bake.py`). Neuer Pipeline-Test: Straßenschild-GLB hat Flächen im Bake- **und** im Etikett-Material. |
| 2 | Etiketten mit zusammengefallenen UVs, Weltprojektion entlang X | `bm.faces.new()` lässt in Blender 5.2 die Flächennormalen auf (0,0,0) | `bm.normal_update()` vor jeder UV-Zuweisung (`kit.py`) |
| 3 | 11 von 21 Exporten scheiterten mit `UV_OVERLAP`, obwohl nichts überlappte | Die Prüfung verglich Etikett-UVs (eigene Textur) mit Bake-Inseln (andere Textur) | Überlappung wird **pro Material** gemessen (`scene.py`); Lightmaps nutzen UV1 |
| 4 | Goldbarren: 99,8 % Überlappung, alle 108 Flächen auf einem 0,2 % breiten Streifen | `smart_project(correct_aspect=True)` nimmt das Seitenverhältnis aus irgendeinem Bild im aktiven Material. Hier war es das 256×64-Etikett. | Für quadratische Bake-Ziele `correct_aspect=False` (`baker.py`, `hero_bake.py`). Danach liegen die Inseln auf 0–0,30 × 0–1. Alle 21 neu gebaut, damit Code und Assets übereinstimmen. |
| 5 | Goldbarren nach dem Neubau trotzdem `UV_OVERLAP` 70,6 % | Beide Barren-Enden tragen dieselbe Prägung und teilen **absichtlich** eine Zelle im Etikett-Atlas. Die Prüfung zählte das als Konflikt. | Etikett-Materialien (`uw_keep = 1`) sind Decals und werden aus der Überlappungsprüfung genommen (`scene.py`). Der Pipeline-Test mit absichtlich gestapelten UVs schlägt weiter fehl. |

## Ergebnis je Asset

| Asset | Dreiecke | Materialslots nach dem Bake | Bake-Zeit (s) | Atlas-Abdeckung |
|---|---|---|---|---|
| SM_LA_TrafficLight | 898 | 8 | 101 | 1.00 |
| SM_LA_Hydrant | 726 | 2 | 141 | 1.00 |
| SM_LA_TrashCan | 734 | 3 | 123 | 1.00 |
| SM_LA_BusStop | 496 | 7 | 138 | 0.93 |
| SM_LA_Dumpster | 442 | 5 | 154 | 0.98 |
| SM_LA_PhoneBooth | 230 | 5 | 136 | 0.99 |
| SM_LA_NewspaperBox | 138 | 5 | 144 | 0.99 |
| SM_LA_ParkingMeter | 154 | 5 | 92 | 1.00 |
| SM_LA_StreetSign | 178 | 4 | 73 | 1.00 |
| SM_Prop_CashBundle | 88 | 1 | 120 | 1.00 |
| SM_Prop_Phone | 92 | 3 | 161 | 1.00 |
| SM_Prop_GoldBar | 120 | 2 | 70 | 1.00 |
| SM_Prop_DrugBrick | 220 | 2 | 192 | 1.00 |
| SM_Prop_Duffel | 348 | 3 | 131 | 1.00 |
| SM_Prop_Barrel | 794 | 2 | 190 | 1.00 |
| SM_Prop_Pallet | 880 | 1 | 156 | 0.90 |
| SM_Prop_Toolbox | 220 | 3 | 210 | 0.89 |
| SM_Prop_Workbench | 332 | 5 | 182 | 1.00 |
| SM_Prop_Vest_Light | 418 | 2 | 130 | 1.00 |
| SM_Prop_Vest_Heavy | 858 | 4 | 140 | 0.99 |
| SM_Prop_Helmet_Tactical | 508 | 4 | 118 | 0.98 |

21 Props, Bake-Zeit gesamt 48.4 min

Export: `Tools/uwp export --profile gate` → **21 / 21 PASS**, 0 Fehler, 0 Warnungen (nach Fehler 5).

Vorher/Nachher (Cycles CPU, 32 Samples, gleiche Kamera): `Docs/Reports/renders_prop02/before_after.jpg`
(8 Props); alle 12 Nachher-Bilder: `Docs/Reports/renders_prop02/after_all.jpg`.

## Ehrlicher Blick auf die Bilder

Bei 600 px Bildbreite ist der Unterschied zwischen Vorher und Nachher **klein**. Der Gewinn dieses Tasks liegt in
der korrekten, prüfbaren Pipeline: Etiketten bleiben scharf, Lampen leuchten, die UVs sind sauber, alle 21 sind
exportiert. Ein sichtbarer Qualitätssprung ist es noch nicht.

Auf den Bildern sind Mängel zu sehen, die es **vor und nach** dem Bake gibt. Sie kommen auf die Nacharbeitsliste
T-QA-05 vor dem Shader-Pass, wie es die Eigentümerin vorgegeben hat:

| Prop | Mangel | Ursache / Ansatz |
|---|---|---|
| Hydrant, Mülleimer (auch Container und Werkzeugkiste) | Rautenblech-Muster scheint durch den Lack | Alle `paint_*`-Materialien nutzen den Scan `metal_plate` mit Normalstärke 0,5 (`props/kit.py`). Lack braucht eine eigene, ruhige Normal-Map oder Stärke ≈ 0. |
| Container | schwarzer, keilförmiger Spalt vorne links | Geometrie oder Normalen der Seitenwand prüfen |
| Goldbarren | Prägung wirkt wie ein hellgrauer Aufkleber | Prägung als Höhen- und Normal-Detail in Gold statt als helles Etikett |
| Fass | Rostflecken zu groß und zu gleichmäßig („Tupfen“) | Rost-Maske mit kleinerem Maßstab und Kanten- und Bodenbetonung |
| Ampel | Lampengehäuse sehr klein zum Mast | Proportionen gegen ein Referenzfoto prüfen |

## Ehrliche Lücken

- **Keine unabhängige Bewertung**, keine Phase-8-Aufnahme je Prop. Status bleibt WIP und ist nicht AAA.
- Der Goldbarren nutzt nur etwa 30 % der Atlasfläche. Die langen Inseln stapeln sich, und der Packer dreht sie
  nicht günstiger. Bei 25 cm Objektlänge sind das immer noch mehr als 4 px/mm.
- Etiketten sind gerenderte Schrift ohne Abnutzung. Sie bekommen den Abrieb nicht mit.
- Nur lavapipe/Cycles-CPU, keine GPU-Abnahme.
- Bake-Zeit: Die Zahlen oben entstanden auf 4 Kernen parallel zu Godot-Tests. Allein laufen sie etwa halb so lang.
