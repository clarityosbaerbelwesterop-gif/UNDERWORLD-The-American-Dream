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

## Vier Fehler im Werkzeug, gefunden und behoben

Jeder dieser Fehler ließ Assets still kaputtgehen. Die Exportprüfung zeigte nur einen Teil davon.

| # | Wirkung | Ursache | Behebung |
|---|---|---|---|
| 1 | Etiketten und Ampellinsen nach dem Bake **leer**: Slot da, Text weg | `materials.clear()` setzt jede Fläche auf Slot 0 | Materialindex pro Fläche sichern und wiederherstellen (`hero_bake.py`). Neuer Pipeline-Test: Straßenschild-GLB hat Flächen im Bake- **und** im Etikett-Material. |
| 2 | Etiketten mit zusammengefallenen UVs, Weltprojektion entlang X | `bm.faces.new()` lässt in Blender 5.2 die Flächennormalen auf (0,0,0) | `bm.normal_update()` vor jeder UV-Zuweisung (`kit.py`) |
| 3 | 11 von 21 Exporten scheiterten mit `UV_OVERLAP`, obwohl nichts überlappte | Die Prüfung verglich Etikett-UVs (eigene Textur) mit Bake-Inseln (andere Textur) | Überlappung wird **pro Material** gemessen (`scene.py`); Lightmaps nutzen UV1 |
| 4 | Goldbarren: 99,8 % Überlappung, alle 108 Flächen auf einem 0,2 % breiten Streifen | `smart_project(correct_aspect=True)` nimmt das Seitenverhältnis aus irgendeinem Bild im aktiven Material. Hier war es das 256×64-Etikett. | Für quadratische Bake-Ziele `correct_aspect=False` (`baker.py`, `hero_bake.py`). Danach liegen die Inseln auf 0–0,30 × 0–1. Alle 21 neu gebaut, damit Code und Assets übereinstimmen. |

## Ergebnis je Asset

BAKE_TABLE

Export: `Tools/uwp export --profile gate` → EXPORT_RESULT

Vorher/Nachher (Cycles, gleiche Kamera): `Docs/Reports/renders_prop02/before_after.jpg`.

## Ehrliche Lücken

- **Keine unabhängige Bewertung**, keine Phase-8-Aufnahme je Prop. Status bleibt WIP und ist nicht AAA.
- Der Goldbarren nutzt nur etwa 30 % der Atlasfläche. Die langen Inseln stapeln sich, und der Packer dreht sie
  nicht günstiger. Bei 25 cm Objektlänge sind das immer noch mehr als 4 px/mm.
- Etiketten sind gerenderte Schrift ohne Abnutzung. Sie bekommen den Abrieb nicht mit.
- Nur lavapipe/Cycles-CPU, keine GPU-Abnahme.
- Bake-Zeit: Die Zahlen oben entstanden auf 4 Kernen parallel zu Godot-Tests. Allein laufen sie etwa halb so lang.
