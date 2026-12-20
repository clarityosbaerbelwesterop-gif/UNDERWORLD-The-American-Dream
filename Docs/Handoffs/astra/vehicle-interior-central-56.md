# T-VEH-07 · Zentrale Wiederholung Fußraum · 20.12.2026

## Ergebnis

B’s Generator-, Export- und Teständerungen wurden aus Commit `acc58b045207463b3c762fc926fa69658d7f4c46` per `--no-ff` integriert. Der Merge auf `agents/opencode-astra` ist `1e808fbf`.

Die aktuellen Godot-Messskripte wurden im vorhandenen, ignorierten Projekt `Builds/footwell56/GodotProject` ausgeführt. Es wurden sechs Fahrzeuge, Fahrer- und Beifahrersitz sowie je drei Samples vermessen. Godot meldet `measured=6 through_floor=0 through_road=0`. Die reproduzierte Messung liegt unter `/tmp/opencode/astra-footwell-central-7KqENi/godot-measure.log`. Die Python-Suite nutzte diese Messdumps und B’s bereits exportierte GLBs; `/tmp/opencode/astra-footwell-central-7KqENi/python-test.log` meldet **10/10 PASS**.

Die Ausgabe zeigt im Van den kleinsten zentral gemessenen Panel-zu-Karosserie-Abstand von **2,95 mm** und eine kleinste Fersenluft von **1,05 mm** beim Beifahrer und **1,38 mm** beim Fahrer. Die Testschwellen und exportierten LOD0/1/2-Meshes wurden geprüft.

## Gegenproben

| `UW_FOOTWELL_SABOTAGE` | Exit | Ergebnis |
|---|---:|---|
| `wall` | 1 | 7 fehlgeschlagene Assertions |
| `slab` | 1 | 73 fehlgeschlagene Assertions und 1 `ValueError`, ausgelöst wenn die manipulierte Bodenhöhe den gemessenen Fersenhalt verletzt |
| `arch` | 1 | 33 fehlgeschlagene Assertions |

Alle Modi verändern die produktiven Fußraumprofile. Der zusätzliche `ValueError` im `slab`-Modus ist die erwartete Verletzung der Fersenauflage; er ist als Testfehler ausgewiesen und wird nicht als einzelner sauberer Assertion-Fehler gezählt.

## Korrektur zur alten Sandbox-Ausgabe

Ein älterer Log `Builds/footwell56/test-final.log` im B-Arbeitsbaum meldet `NameError: boot` aus einer damaligen Testdatei. Die integrierte Testdatei greift in der Ausgabe auf `shoes` zu. Der zentrale Lauf mit vollständigen Messdumps besteht 10/10; es war keine zusätzliche Python-Codeänderung erforderlich.

## Exportwarnungen

Das vorhandene `export-final.log` endet mit `[UWP] RESULT: PASS (exit 0) assets=6` und enthält sechs erfolgreiche Round-trips. Im selben Log stehen aber auch 12 Meldungen `Mesh Interior_LOD1/2 is not valid, and may be exported wrongly` sowie 24 Tangentenwarnungen (`Frame`/`Interior`). Damit ist die Pipeline-PASS-Ausgabe dokumentiert; die Warnungen sind ein offener Export- und Sichtprüfpunkt. Es gab hier keinen erneuten Export.

## Grenzen

Keine RTX-Sichtprüfung, kein Messlauf beim Ein- und Ausfedern und noch kein Gesamtgate auf dem integrierten Commit. Die Warnungen im bestehenden Exportlog sind nicht visuell beurteilt. B’s Handoff dokumentiert den Sandbox-Export für sechs Fahrzeuge mit Round-trip 6/6; die Produktions-Blends und GLBs wurden durch diesen Merge nicht geändert.
