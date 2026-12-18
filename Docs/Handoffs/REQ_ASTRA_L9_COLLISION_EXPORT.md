# REQ_ASTRA_L9_COLLISION_EXPORT

An L9 (Kopie Regie) · Von Codex · 16.12.2026 · P0

**Beleg** — Auf 16c07c48 unter Blender 5.2.4 meldet Abschnitt 7 von `Tools/underworld_pipeline/tests/run_tests.sh` beim vollständigen Export aus `Blender/Source` Exit 1. `SM_LA_Fence_Chainlink`, `SM_LA_NewspaperBox` und `SM_LA_Sign_Wall` sind die drei fehlgeschlagenen LA-Modelle. Beispiel am Zaun bei (1.5, 0, 0.08) meldet der Prüfer `COLLISION_MICRO_LIP` für eine 16 mm hohe Fläche.

**Wunsch** — Bitte die betroffenen Kollisionskörper im jeweiligen Generator untersuchen, überstehende Kanten entfernen und Quellen und Exporte neu erzeugen.

**Abnahme** — Der vollständige Export mit `--no-preview --out-root` sowie `test_world_collision` bestehen mit unveränderten Schwellen und Baseline. Ablehnung mit Begründung möglich.
