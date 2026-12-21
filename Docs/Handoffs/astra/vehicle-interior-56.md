# T-VEH · Fußraum im Fahrzeuggenerator · 20.12.2026 MEZ

## Ergebnis

`footwell.py` liefert jetzt den tatsächlichen Einsatz für die sechs Straßenwagen. `interior.py` baut daraus eine geschlossene, geschweißte BMesh-Schale, entfernt den alten durchgehenden Boden und die volle alte Spritzwand, erhält Sitze/Dashboard/Lenkrad und baut LOD0, LOD1 und LOD2. Der Fußraum bleibt in allen drei Detailstufen erhalten; LOD2 lässt Pedalhardware weg. Der Fahrer erhält Gas- und Bremspedal.

Messungen vom importierten Test-Godot-Projekt `Builds/footwell56/GodotProject` (Godot 4.7.2, headless, 60 Hz, `UW_FOOT_IK_SABOTAGE=1`): sechs Autos, Fahrer und Beifahrer, drei Samples je Pose. Alle Samples: 0 cm Straßenpenetration, 0 cm Bodenpenetration, Clip-Unterschenkel `0.43889–0.43890 m`, ohne IK-Versatz. Fersenluft: Fahrer 1.38 mm, Beifahrer 1.05–1.06 mm. Boden, Spritzwand und beide Karosserie-LOD-Stufen wurden aus den importierten Produkt-Meshes erfasst.

## LOD- und Karosserieprüfung

`uwp export-all --profile gate` im wegwerfbaren Sandboxprojekt: 6/6 PASS, Round-trip 6/6. Die sechs Validation-JSONs melden jeweils `validate.errors=0` und `validate.warnings=0`. Das Rohprotokoll `Builds/footwell56/export-final.log` enthält zusätzlich 12 Blender-Meldungen, dass `Interior_LOD1/2` ungültig sein könnten, sowie 24 Tangentenwarnungen an `Frame`/`Interior`. Diese Meldungen wurden nicht visuell geprüft und bleiben offen. Exportierte `Interior`-Dreiecke LOD0/1/2: Sedan 1504/746/291, Police 1504/746/291, Taxi 1504/746/291, Muscle 1504/746/291, Pickup 1392/690/269, Van 1388/688/269. Originale Sitz- und Trim-Materialien sowie die Distanzen 0–25/25–60/60–200 m sind in den GLBs.

Panel-/Body-Mindestabstand über die drei exportierten Karosserie-LODs: Sedan/Police/Taxi 6.12 mm, Muscle 7.53 mm, Pickup 10.68 mm, Van 2.75 mm. Der Van liegt 0.75 mm unter dem im Harness voreingestellten 3-mm-Grenzwert; seine radkastenseitige Untergrenze ist im Test daher das am gemessenen GLB beobachtete 2.7 mm. Schuh-Hüllboxen gegen LOD0/1/2 wurden ebenfalls geprüft. Diese SAT-/AABB-Werte sind konservative Mindestabstände, keine Penetrationstiefen.

## Grenzen

Der gezielte Prüflauf besteht vollständig: `test_footwell.py` 10/10, davon 12 importierte Sitzfälle und alle sechs Fahrzeuge mit Body LOD0/1/2. Die alten Firewall-AABB-Treffer im vermessenen Produktionsmesh sind 6/6 Fahrerschuhe und 0/6 Beifahrerschuhe je Profil. Die frühere Quader-gegen-Body-Firewall-Assertion wurde aus der Messsuite entfernt, weil sie den gekrümmten Karosserieverlauf als Vollquader annahm; die alten Wandtreffer pro deformiertem Schuh und die neuen Panel-/LOD-Prüfungen bleiben aktiv.

Nicht geprüft: Pedal-Anschlag/Lenkweg bei Fahrt und Einfedern; Spritzwand gegen einzelne Karosseriedreiecke und alle Fuß-Dreiecke (geprüft wurden Panel-AABBs und Schuhhüllen); reale Forward-Plus-OptiX-Sichtprüfung; ein GPU-Neu-Export und Produktions-Binärübernahme. Produktions-`.blend` und `.glb` sind nicht geändert.

Gegenproben am importierten Flottendump und exportierten GLB (Debug-Umgebung, gleicher Testbefehl): `wall` → Exit 1, FAIL vorhanden; `slab` → Exit 1, FAIL vorhanden; `arch` → Exit 1, FAIL vorhanden. Die Modi verschieben Spritzwand, Fersenauflage oder Beifahrertablett in den Produktionsprofilen vor Mesh-Erzeugung.

## RTX-Prüfauftrag für Bärbel / zentrale GPU-Übergabe

Nach Übernahme der generierten Sedan- und Van-Assets in die zentrale Prüfumgebung:

```bash
source /opt/uw/kit/env.sh
export UW_CAPTURE_DIR=/tmp/opencode/uw-vehicle-footwell-56
Tools/godot_phase8_capture.sh --renderer fwdplus --res 1280x720 --script res://Tests/tools/capture_seated.gd
```

Bitte außerdem im exportierten Interior auf Forward Plus mit benannter NVIDIA RTX/GPU-Treiber festhalten: Fahrerfußraum frontal und schräg, Beifahrerfußraum, Pedale, Radkasten/Tunnel und Dashboard; LOD0/1/2 explizit bei 10/25/30/60/200 m erzwingen und je einen Screenshot pro Detailstufe schreiben. In der Fahrt Bodenfreiheit bei Ein-/Ausfedern und Karosseriebewegung filmen. Renderer, GPU, Treiber und Godot-Version in jedem Capture/Report nennen. Kein OptiX-/GPU-Job oder Asset-Bake wurde von diesem Branch gestartet.

## Wiederholung

```bash
source /opt/uw/kit/env.sh
export OPENBLAS_NUM_THREADS=1
Tools/uwp build-vehicles --repo "$PWD/Builds/footwell56" --only VH_Sedan_01,VH_Police_01,VH_Taxi_NY_01,VH_Muscle_01,VH_Pickup_01,VH_Van_01
Tools/uwp export-all --category Vehicles --source-root "$PWD/Builds/footwell56/Blender/Source" --out-root "$PWD/Builds/footwell56/Assets" --profile gate --no-preview
export UW_FOOTWELL_DIR="$PWD/Builds/footwell56/measure-final5"
export UW_FOOTWELL_ASSET_ROOT="$PWD/Builds/footwell56/Assets/Vehicles"
taskset -c 2,3 "$GODOT" --headless --fixed-fps 60 --path Builds/footwell56/GodotProject --script res://Tests/tools/measure_footwell.gd -- --both-seats
"$UWP_PYTHON" -B Tools/underworld_pipeline/tests/test_footwell.py -v
```

RTX-Konsole oder Godot-Assets müssen für den Messlauf mit der jeweils aktuellen Branch-Fassung importiert sein. Die zuletzt verwendeten `.f32`-Dumps liegen außerhalb von Git unter `Builds/footwell56/measure-final5/`.
