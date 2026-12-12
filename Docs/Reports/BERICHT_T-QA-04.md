# Bericht T-QA-04 – Welt-Kollisions-Audit: Kollision = Bild, in beide Richtungen

**Stand:** 2026-12-11 · **Branch:** `claude/t-qa-04-world-collision-audit` · **Status:** zur Prüfung (Bot 1 merged)

## Worum es geht

Die häufigste Spieler-Beschwerde in Open-World-Shootern ist „unsichtbare Wand“ oder „ich bin durch die Wand
gelaufen“. Bisher prüfte kein Test, ob das, was in Los Angeles **gezeichnet** ist, auch das ist, was **kollidiert**.
Dieser Test misst das jetzt über die ganze offene Welt (16 Zellen) und erlaubt nur noch Verbesserungen.

## Methode (`GodotProject/Tests/test_world_collision.gd`)

1. Jede gezeichnete, undurchsichtige LOD0-Fläche bekommt kurzzeitig ein Trimesh auf einer Prüf-Ebene (Layer 20).
   LOD1+ (`visibility_range_begin > 0`) wird übersprungen, damit nichts doppelt zählt.
2. Raster alle 4 m: Boden suchen; Punkte innerhalb eines Festkörpers werden verworfen. Ergebnis: 19 403 erreichbare
   Punkte.
3. Von jedem Punkt gehen horizontale Strahlen (5 m) in Knie- und Brusthöhe (0,5 / 1,4 m) in 8 Richtungen.
   Insgesamt sind das 310 448 Strahlenpaare. Verglichen wird die erste **gezeichnete** Fläche mit dem ersten
   **Festkörper** (World-Layer 1, die echten Spiel-Kollider), mit 0,35 m Toleranz:
   - gezeichnet, nicht fest → Körper oder Kugel geht durch etwas Sichtbares („walk-through“);
   - fest, nicht gezeichnet → unsichtbare Wand.
4. Jeder Fund wird dem platzierten Kit-Teil zugeordnet. Gesamtzahl und Zahl pro Teil werden gegen
   `Tests/Data/world_collision_baseline.json` geprüft und dürfen **nur sinken**. Die Toleranz beträgt 0,5 % + 2 Strahlen
   Rundungsrauschen bei anderer CPU.
5. Laufzeit des Sweeps: 19,3 s.

## Ergebnis (Ausgangswert, eingefroren)

| | Strahlen |
|---|---|
| Durchlaufbar (gezeichnet, nicht fest) | **742** |
| Unsichtbare Wand (fest, nicht gezeichnet) | **4 092** |

Die größten Verursacher:

| Kit-Teil | durchlaufbar | unsichtbar | Ursache (aus Einzelteil-Audit) |
|---|---|---|---|
| SM_LA_Bush | 41 | 1 228 | Box 1,6 × 1,6 × 1,5 m um Blattkugeln |
| SM_LA_Bldg_OfficeDowntown | 0 | 680 | Grundriss-Box über zurückgesetzter Eingangszone |
| SM_LA_Fence_Chainlink | 0 | 624 | Box 3,0 × 0,08 m um dünne Drähte: blockt Körper (gewollt), aber auch Schüsse durch sichtbare Lücken |
| SM_LA_Bldg_Hangar | 0 | 396 | Box über offenem Tor |
| SM_LA_Bldg_VillaCrestmont | 250 | 191 | Anbau/Veranda ohne Kollider |
| SM_LA_Bldg_Motel | 225 | 72 | Laubengang und Anbau ohne Kollider |
| SM_LA_BusStop | 49 | 206 | Dach ohne Kollider, Box zu groß |
| SM_LA_Bldg_Warehouse | 166 | 4 | Rampe/Anbau ohne Kollider |
| SM_LA_PhoneBooth | 0 | 143 | volle Box um offenen Ständer |

## Gegenprobe (Sabotage)

Mit `UW_COLLISION_SABOTAGE=1` (nur Debug-Build) werden die UCX-Kollider von SM_LA_TrashCan vor dem Sweep entfernt.
Ergebnis: **FAIL (2)**. Die Prüfung „kein Kit-Teil wurde schlechter“ nennt `["SM_LA_TrashCan"]`. Der Test erkennt
also einen fehlenden Kollider.

## Werkzeug für die Behebung

`GodotProject/Tests/tools/audit_piece_collision.gd` prüft einzelne GLBs isoliert, ohne Stadt. Es nutzt ein
0,5-m-Raster um die Bounding-Box und listet die 12 schlimmsten Stellen mit Koordinaten.
Aufruf: `UW_PIECES=res://Assets/Environment/LA/<Name>/<Name>.glb,... godot --headless --path GodotProject --script res://Tests/tools/audit_piece_collision.gd`.
Damit ist T-QA-04b (Kollider ans Bild anpassen) gezielt umsetzbar.

## Offen / ehrlich

- Dieser Task **misst und friert ein**, er behebt nichts. Die Behebung ist T-QA-04b, gestapelt auf T-BLDG-03, weil
  dieselben Gebäude-Dateien betroffen sind.
- Wer von QA-04 und BLDG-03 als Zweiter gemergt wird, muss die Baseline neu schreiben
  (`UW_COLLISION_WRITE_BASELINE=1`), weil BLDG-03 zwei Gebäude ersetzt.
- Nur LA, nicht NY. Nur horizontale Strahlen; Decken, Treppen und Böden prüft dieser Test nicht.
- Durchlaufbare Stellen sind gemessen, aber **nicht im Spiel abgelaufen**. Kein GPU-Bild, keine Spieler-Begehung.
