# Bericht T-BLDG-03 – Laden und Garage in der Fassaden-Grammatik neu gebaut

**Autor:** Claude Code · **Datum:** 2026-12-11 · **Status:** READY FOR REVIEW · **Basiert auf:** T-PROP-02

## Problem
`SM_LA_Bldg_ShopStucco` und `SM_LA_Bldg_GarageM01` stammten noch aus dem Ur-Kit (`build_la_kit.py`): Kisten mit Flachfarben. Die Garage hatte zusätzlich schwarze Nähte an den Ecken, weil sich Flächen überlappten. Beide Gebäude sind die häufigsten in der offenen Welt: In LA stehen 91 Garagen und 92 Läden. Die Garage ist außerdem die M01-Missionsgarage.

## Was
- **`SM_LA_Bldg_ShopStucco`** (10 × 8 × 7,2 m, 1 464 Dreiecke, 8 Materialien):
  - Ziegelsockel, Schaufensterrahmen, 4 Obergeschossfenster mit Stürzen und Bänken, 2 Fenster-Klimageräte.
  - Gurt- und Kranzgesims, rote Markise.
  - Schild „MERCADO ELENA – ABARROTES“ (fiktiv, DRAFT), Werbefläche an der Seite.
  - Hintertür, Flachdach mit Attika, Dachaufbau, Lüfter, Fallrohr.
- **`SM_LA_Bldg_GarageM01`** (12 × 10 m, 1 526 Dreiecke, 8 Materialien):
  - Schale ohne überlappende Flächen: Seitenwände über die volle Tiefe, Front und Rückwand dazwischen, Boden eingerückt. Die schwarzen Nähte sind damit weg.
  - Betondach mit Attika und Abdeckung, Pilaster, Sockel.
  - Lamellen-Rolltor oben im Tor, Schild, vergittertes Bürofenster, Fallrohre.
  - Innen: Werkbank am alten Platz, Lochwand, Regal, Fässer, Reifen, Leuchtstoffröhre.
  - 11 Kollisionskörper statt eines Trimesh der Sichtgeometrie.
- **Grammatik** (`props/buildings.py`): `facade(sill_mat=...)`, neue Bausteine `window_ac` und `downpipe`. Beide Gebäude stehen in `BUILDINGS`. Die alten Builder sind aus `environment/build_la_kit.py` entfernt, damit es pro Asset genau eine Quelle gibt.
- **Sockel aus Rezepten:** `P.sockets` (T-PROP-02) erzeugt `SOCKET_PackageBench` an derselben Stelle wie vorher.

## Gameplay-Geometrie unverändert
Regel aus *opengame-world-physics*: Ein Kunst-Pass bewegt keine Gameplay-Geometrie. Gemessen sind Blender-Koordinaten in Metern; die Front liegt auf −Y.

| Element | Vorher (Trimesh der Sichtgeometrie) | Nachher (UCX-Körper) |
|---|---|---|
| Bodenplatte | 12 × 10, z 0–0,16 | identisch |
| Seitenwände | x ±5,7…±6,0, über die volle Tiefe | identisch |
| Rückwand | y 4,7–5,0 | identisch |
| Front links/rechts | x −6,0…−2,4 und 2,4…6,0 | identisch |
| **Tor** | **4,8 m breit, 3,48 m hoch** | **identisch** |
| Dach | z 4,6–4,9 | z 4,6–5,4 (Attika, nicht begehbar) |
| Werkbank | Platte 2,8 × 0,9 auf Beinen, Oberkante 0,94 | Block 2,8 × 0,9, Oberkante 0,94 |
| Neu | – | Regal an der rechten Wand, Fässer in der hinteren linken Ecke |
| Sockel `SOCKET_PackageBench` | (0; 0,94; −3,95) Godot | identisch |

- Das größte Bodenfahrzeug, der Van (2,16 × 2,42 m), passt durch das Tor (4,8 × 3,48 m).
- Regal und Fässer liegen in M01 hinter den Level-Innenwänden, also außerhalb des spielbaren Raums. Die M01-Tests sind Teil des Gates.

## Nachweise
- Release-Gate: beide PASS, 0 Fehler, 0 Warnungen.
- Cycles-Kontaktblatt vorher/nachher: `renders_bldg03/cycles_before_after.jpg`.
- Aus der Engine (lavapipe, `Tests/tools/capture_garage_m01.gd`), M01 vorher/nachher: `renders_bldg03/m01_ingame_before_after.jpg`.
- `Tests/run_all.sh` auf frischer Worktree: siehe PR.

## Ehrlich offen
- **In M01 sieht man wenig davon.** Der Level-Builder zeichnet seit T-LVL-02 eigene helle 10 × 8-m-Innenwände mit 3-m-Tür über das 12 × 10-m-GLB, und die verdecken Tor, Innenwände und Lochwand großenteils.
- **Die Flanken-Tür ist blind.** Die Personaltür in der Nordwand, im Layout §5 als zweite Flankenroute vorgesehen, führt in eine geschlossene 1,55 m breite Tasche zwischen Innenwand und Gebäudehülle. Das war schon vorher so; Folgeaufgabe **T-LVL-03** (Innenraum = GLB, echte Tür im GLB, Navmesh-Test durch beide Türen).
- **Wiederholung.** Dieselbe Garage samt M01-Werkbank steht 91-mal in LA, der Laden mit demselben Schild 92-mal. Varianten folgen in T-BLDG-04 (Grammatik-Parameter, Schild-Pool).
- **Draw-Calls.** Der Laden hat jetzt 8 statt 5 Materialien, die Garage 8 statt 4, bei 183 Instanzen ist das spürbar (Laden 240 → 1 464 Dreiecke, Garage 168 → 1 526; LOD1/LOD2 halbieren jeweils). Ein Budget-Test und `visibility_range` fehlen noch (T-PERF-01).
- Kein Hero-Bake auf Gebäuden: Sie nutzen kachelnde CC0-Materialien mit Welt-UVs, ohne Decals und ohne Verschmutzung. Keine unabhängige Kunst-Review, Status WIP. Visuell nur auf lavapipe geprüft, keine GPU.
