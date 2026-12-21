# T-VEH-07-05 · Korrektur isolierter Interior-LOD-Dreiecke · 20.12.2026

## Ursache und Änderung

Beim Bereinigen doppelter Faces nach der Interior-LOD-Decimation blieben freistehende Dreiecke zurück: vier in `Interior_LOD1` und sieben in `Interior_LOD2` je Fahrzeug. Deren drei Kanten waren vollständig offen. Der Builder entfernt jetzt zuerst die Duplikate, sucht danach erneut nach einzelnen Dreiecken mit drei Boundary-Kanten und löscht diese einschließlich loser Kanten/Vertices. `Frame`- und `Interior`-n-gons werden vor der Tangentenerzeugung trianguliert.

## Verifikation

- Frischer Scratch-Build und Strict-Export für sechs Fahrzeuge (`/tmp/opencode/astra-boundary-final-clean`): **6/6 PASS**. Pro Fahrzeug werden 4 doppelte + 4 isolierte LOD1-Dreiecke und 7 doppelte + 7 isolierte LOD2-Dreiecke entfernt.
- Export enthält keine offenen Boundary-Kanten an `Interior_LOD1/2`, keine ungültigen LOD-Meshmeldungen und keine Tangentenfehler. Produktions-`.blend` und `.glb` blieben unberührt.
- Normaler GLB-Meshcheck: **10 PASS**, zwei Survey-Tests ohne Godot-Dumps übersprungen. Geprüft werden Tangentenattribute, doppelte Dreiecke, offene Kanten und LOD-Triangle-Counts.
- Vollständiger Lauf `Tools/underworld_pipeline/tests/run_tests.sh`: **UWP TESTS: PASS**, 110 `[TEST][PASS]`-Zeilen. Log: `/tmp/opencode/astra-uwp-boundary-regression-clean.log`.
- Früherer Sitz-/Boden-Survey für sechs Autos, beide Sitze, drei Samples je Pose: `measured=6 through_floor=0 through_road=0` (`/tmp/opencode/astra-footwell-central-7KqENi/godot-measure.log`).

## Gegenproben

| Modus | Exit | Ergebnis |
|---|---:|---|
| `UW_FOOTWELL_SABOTAGE=duplicate` | 5 | Echter Sedan-Builder verwirft ungültigen `Interior_LOD1` mit Blender-`ValueError`. |
| `UW_FOOTWELL_SABOTAGE=boundary` | 1 | Der normale GLB-Test erkennt 12 offene LOD1- und 21 offene LOD2-Kanten im sabotierten Sedan. |
| `wall` | 1 | 7 fehlgeschlagene Assertions mit finaler Testdatei. |
| `slab` | 1 | 73 fehlgeschlagene Assertions + 1 erwarteter `ValueError` zur Fersenauflage. |
| `arch` | 1 | 33 fehlgeschlagene Assertions. |

Die beiden neuen Gegenproben sind in UWP-Stufe 9b integriert. Einzelprotokolle: `/tmp/opencode/astra-uwp-boundary-regression-clean/logs/footwell_duplicate_sabotage.log` und `/tmp/opencode/astra-uwp-boundary-regression-clean/logs/footwell_boundary_sabotage_check.log`. Vollständiger UWP-Log: `/tmp/opencode/astra-uwp-boundary-regression-clean.log` (**110 PASS**).

## Gesamtgate und offene Prüfung

Vorgänger `d5d189f4`: frischer `RUN_ALL: PASS`, **3.202 Prüfungen in 68 Suiten** (`/tmp/opencode/astra-gate-d5d189f4-09paLN.log`). Folgecommit `39024caa` benötigt einen eigenen frischen Gesamtgate auf der RunPod-RTX 4090. Der erste Pod-Transfer wurde vor Upload durch einen Verzeichnis-Symlink beim Hashen abgebrochen; noch kein Folgegate gestartet. RTX-Sichtprüfung und Federwegsmessung bleiben offen.
