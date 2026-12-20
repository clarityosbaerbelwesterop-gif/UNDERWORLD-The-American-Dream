# T-VEH-07 · Zentrale Wiederholung Fußraum · 20.12.2026

## Ergebnis

B’s Generator-, Export- und Teständerungen wurden aus Commit `acc58b045207463b3c762fc926fa69658d7f4c46` per `--no-ff` integriert. Der Merge auf `agents/opencode-astra` ist `1e808fbf`.

## LOD-/Tangenten-Korrektur

Die Quellprüfung zeigte, dass der Blender-Exporter bei vorhandenen `Interior_LOD1/2`-Meshes pro Fahrzeug 4 bzw. 7 doppelte Dreiecke entfernen musste. `Frame` und `Interior` hatten außerdem n-gons, wodurch `Mesh.calc_tangents()` abbrach. `interior.py` entfernt jetzt wiederholte Flächen nach der LOD-Decimation und nach dem Fußraum-Merge, validiert die Meshes vor UV-/GLB-Export und trianguliert n-gons in `Frame`/Interior vor der Tangentenerzeugung.

Auf einem temporären Repo (`/tmp/opencode/astra-footwell-fix-scratch`) wurden alle sechs Straßenwagen mit dem Generator neu gebaut und per `uwp export-all --category Vehicles --profile gate --no-preview` exportiert. Ergebnis: **6/6 PASS**, 6/6 Round-trips, 0 Blender-Ausgaben zu ungültigen `Interior_LOD1/2`-Meshes und 0 Tangentenwarnungen. Der Builder meldet pro Fahrzeug die Entfernung von 4 LOD1- und 7 LOD2-Flächen. Die Produktions-`.blend` und `.glb` wurden nicht geändert.

Godot 4.7.2 importierte die sechs Scratch-GLBs. Die neue Datenmessung meldet `measured=6 through_floor=0 through_road=0`. Mit den Messdumps und GLBs besteht `test_footwell.py` **12/12 PASS**. Der eigenständige GLB-Test läuft ohne Survey-Dumps: 12 Tests, 10 ausgeführt/2 surveyabhängig übersprungen, Exit 0 (`/tmp/opencode/astra-footwell-glb-only.log`).

Die frühere `UW_FOOTWELL_SABOTAGE=duplicate`-Gegenprobe traf nur den Index-Helfer. Pipeline-Stufe 9b prüft jetzt den produktiven Generator: sechs Profile gebaut und exportiert, der GLB-Test bestanden, danach die Bereinigung für einen Sedan-Build deaktiviert. Blender lehnt `Interior_LOD1` erwartungsgemäß ab: Exit 5, `ValueError: mesh validation still requires a repair after duplicate-face cleanup`. Vollständiges Protokoll `/tmp/opencode/astra-uwp-vehicle-regression-final.log`, Sabotageprotokoll `/tmp/opencode/astra-uwp-vehicle-regression-final/logs/footwell_duplicate_sabotage.log`.

Die aktuellen Godot-Messskripte wurden im vorhandenen, ignorierten Projekt `Builds/footwell56/GodotProject` ausgeführt. Es wurden sechs Fahrzeuge, Fahrer- und Beifahrersitz sowie je drei Samples vermessen. Godot meldet `measured=6 through_floor=0 through_road=0`. Die reproduzierte Messung liegt unter `/tmp/opencode/astra-footwell-central-7KqENi/godot-measure.log`. Die Python-Suite nutzte diese Messdumps und B’s bereits exportierte GLBs; `/tmp/opencode/astra-footwell-central-7KqENi/python-test.log` meldet **10/10 PASS**.

Die Ausgabe zeigt im Van den kleinsten zentral gemessenen Panel-zu-Karosserie-Abstand von **2,95 mm** und eine kleinste Fersenluft von **1,05 mm** beim Beifahrer und **1,38 mm** beim Fahrer. Die Testschwellen und exportierten LOD0/1/2-Meshes wurden geprüft.

## Gegenproben

| `UW_FOOTWELL_SABOTAGE` | Exit | Ergebnis |
|---|---:|---|
| `wall` | 1 | 7 fehlgeschlagene Assertions |
| `slab` | 1 | 73 fehlgeschlagene Assertions und 1 `ValueError`, ausgelöst wenn die manipulierte Bodenhöhe den gemessenen Fersenhalt verletzt |
| `arch` | 1 | 33 fehlgeschlagene Assertions |
| `duplicate` | 5 | Builder verwirft ungültiges `Interior_LOD1`; erwarteter Fehler in der echten Generatorvalidierung |

`wall`, `slab` und `arch` verändern die produktiven Fußraumprofile und blieben auch mit der finalen Testdatei rot. `duplicate` schaltet im Debug-Build die produktive Meshbereinigung aus; der normale Builder muss den ungültigen Mesh zurückweisen. Der zusätzliche `ValueError` im `slab`-Modus ist die erwartete Verletzung der Fersenauflage.

## Korrektur zur alten Sandbox-Ausgabe

Ein älterer Log `Builds/footwell56/test-final.log` im B-Arbeitsbaum meldet `NameError: boot` aus einer damaligen Testdatei. Die integrierte Testdatei greift in der Ausgabe auf `shoes` zu. Der zentrale Lauf mit vollständigen Messdumps besteht 10/10; es war keine zusätzliche Python-Codeänderung erforderlich.

## Exportwarnungen

Das Vorfix-`export-final.log` enthält sechs erfolgreiche Round-trips sowie 12 Meldungen `Mesh Interior_LOD1/2 is not valid, and may be exported wrongly` und 24 Tangentenwarnungen (`Frame`/`Interior`). Der spätere Scratch-Neubau und Strict-Export beseitigten diese Warnungen. Pipeline-Stufe 9b reproduziert den Sechs-Fahrzeug-Build/-Export ohne solche Warnungen; Produktionsdateien bleiben unberührt.

## Grenzen

Keine RTX-Sichtprüfung und kein Messlauf beim Ein- und Ausfedern. B’s früherer Exportlog dokumentiert die Warnungen, die mit der neuen Generatorbereinigung auf den sechs Scratch-Fahrzeugen nicht mehr auftreten. Der Gesamtgate auf dem Vorfix-Commit `e9e8dc32` wurde zweimal wegen des Aufruferzeitlimits (10 beziehungsweise 30 Minuten) während `run_tests.sh` beziehungsweise `test_story_world` abgebrochen. Er ergab keinen finalen Pass/Fail. Der Fix-Commit muss den Gate erneut bestehen.
