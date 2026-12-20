# T-VEH-07 · Zentrale Wiederholung Fußraum · 20.12.2026

## Ergebnis

B’s Generator-, Export- und Teständerungen wurden aus Commit `acc58b045207463b3c762fc926fa69658d7f4c46` per `--no-ff` integriert. Der Merge auf `agents/opencode-astra` ist `1e808fbf`.

## LOD-/Tangenten-Korrektur

Die Quellprüfung zeigte 4 beziehungsweise 7 doppelte Flächen pro Auto in `Interior_LOD1/2`. Nachdem der Builder sie löschte, blieben vier beziehungsweise sieben freistehende Dreiecke ohne Nachbarflächen zurück. `interior.py` entfernt nun zuerst die Duplikate und danach erneut erkannte isolierte LOD-Dreiecke. `Frame` und `Interior` hatten außerdem n-gons, durch die `Mesh.calc_tangents()` abbrach; sie werden vor der Tangentenerzeugung trianguliert.

Im frischen Scratch-Repo `/tmp/opencode/astra-boundary-final-clean` wurden alle sechs Straßenwagen neu gebaut und streng exportiert: **6/6 PASS**, keine `OPEN_BOUNDARY`-Meldungen für Interior-LODs, keine ungültigen LOD- oder Tangentenmeldungen. Je Fahrzeug entfernt der Builder vier Duplikate plus vier isolierte Dreiecke in LOD1 und sieben plus sieben in LOD2. Die GLB-Meshprüfung besteht **10 ausgeführte Checks**, zwei Survey-Tests werden ohne Godot-Dumps übersprungen (`normal-check.log`). Produktions-`.blend` und `.glb` blieben unberührt.

Godot 4.7.2 importierte die sechs Scratch-GLBs. Die neue Datenmessung meldet `measured=6 through_floor=0 through_road=0`. Mit den Messdumps und GLBs besteht `test_footwell.py` **12/12 PASS**. Der eigenständige GLB-Test läuft ohne Survey-Dumps: 12 Tests, 10 ausgeführt/2 surveyabhängig übersprungen, Exit 0 (`/tmp/opencode/astra-footwell-glb-only.log`).

`UW_FOOTWELL_SABOTAGE=duplicate` beim echten Sedan-Builder: Exit 5, erwartete Blender-`ValueError` nach ungültigem `Interior_LOD1` (`duplicate-confirm.log`). `UW_FOOTWELL_SABOTAGE=boundary` stellt die isolierten LOD-Dreiecke wieder her; der normale GLB-Test scheitert mit Exit 1 und Randkantenfehlern (`boundary-confirm.log`). Beide Gegenproben laufen außerdem in UWP-Stufe 9b.

Die aktuellen Godot-Messskripte wurden im vorhandenen, ignorierten Projekt `Builds/footwell56/GodotProject` ausgeführt. Es wurden sechs Fahrzeuge, Fahrer- und Beifahrersitz sowie je drei Samples vermessen. Godot meldet `measured=6 through_floor=0 through_road=0`. Die reproduzierte Messung liegt unter `/tmp/opencode/astra-footwell-central-7KqENi/godot-measure.log`. Die Python-Suite nutzte diese Messdumps und B’s bereits exportierte GLBs; `/tmp/opencode/astra-footwell-central-7KqENi/python-test.log` meldet **10/10 PASS**.

Die Ausgabe zeigt im Van den kleinsten zentral gemessenen Panel-zu-Karosserie-Abstand von **2,95 mm** und eine kleinste Fersenluft von **1,05 mm** beim Beifahrer und **1,38 mm** beim Fahrer. Die Testschwellen und exportierten LOD0/1/2-Meshes wurden geprüft.

## Gegenproben

| `UW_FOOTWELL_SABOTAGE` | Exit | Ergebnis |
|---|---:|---|
| `wall` | 1 | 7 fehlgeschlagene Assertions |
| `slab` | 1 | 73 fehlgeschlagene Assertions und 1 `ValueError`, ausgelöst wenn die manipulierte Bodenhöhe den gemessenen Fersenhalt verletzt |
| `arch` | 1 | 33 fehlgeschlagene Assertions |
| `duplicate` | 5 | Builder verwirft ungültiges `Interior_LOD1`; erwarteter Fehler in der echten Generatorvalidierung |
| `boundary` | 1 | Normaler GLB-Test findet 12 offene LOD1- und 21 offene LOD2-Kanten beim sabotierten Sedan |

`wall`, `slab` und `arch` verändern die produktiven Fußraumprofile und blieben rot. `duplicate` schaltet die produktive Meshbereinigung aus und wird vom Builder zurückgewiesen. `boundary` schaltet die Entfernung isolierter Dreiecke aus und lässt den normalen GLB-Test rot werden. Der zusätzliche `ValueError` im `slab`-Modus ist die erwartete Verletzung der Fersenauflage.

## Korrektur zur alten Sandbox-Ausgabe

Ein älterer Log `Builds/footwell56/test-final.log` im B-Arbeitsbaum meldet `NameError: boot` aus einer damaligen Testdatei. Die integrierte Testdatei greift in der Ausgabe auf `shoes` zu. Der zentrale Lauf mit vollständigen Messdumps besteht 10/10; es war keine zusätzliche Python-Codeänderung erforderlich.

## Exportwarnungen

Das Vorfix-`export-final.log` enthält sechs erfolgreiche Round-trips sowie 12 Meldungen `Mesh Interior_LOD1/2 is not valid, and may be exported wrongly` und 24 Tangentenwarnungen (`Frame`/`Interior`). Der spätere Scratch-Neubau und Strict-Export beseitigten diese Warnungen. Pipeline-Stufe 9b reproduziert den Sechs-Fahrzeug-Build/-Export ohne solche Warnungen; Produktionsdateien bleiben unberührt.

## Vollgate und Grenzen

Der erste Fix-Commit `d5d189f4` bestand den frischen Gesamtgate: `RUN_ALL: PASS`, 3.202 Prüfungen in 68 Suiten, Log `/tmp/opencode/astra-gate-d5d189f4-09paLN.log`.

Die anschließende Korrektur entfernt isolierte Dreiecke, die nach der Dublettenbereinigung in den LOD-Meshes zurückblieben. Die vollständige UWP-Pipeline besteht einschließlich Duplicate- und Boundary-Gegenprobe: `UWP TESTS: PASS`, **110 `[TEST][PASS]`-Zeilen** im Log `/tmp/opencode/astra-uwp-boundary-regression-clean.log`.

Weiter offen sind RTX-Sichtprüfung und Federwegsmessung. Der frische `RUN_ALL`-Gate für diese Folgekorrrektur läuft auf der RunPod-RTX 4090; Vorgänger `d5d189f4` bestand den Gate mit 3.202 Prüfungen in 68 Suiten.
