# T-MIS-05 · M07 Brooklyn · 20.12.2026 00:07 MEZ

Status: **Teilweise abgeschlossen**, Branch `agents/astra-story-948aa62e` · SHA wird nach dem Commit ergänzt.

## Ergebnis

Der reguläre Lauf übernimmt beide Dateien aus Profil 2 nach M06. Hauptmenü und Tastatur-Continue bringen Jason auf Brooklyn; Dre, seine Dialogkamera und die normale Eingabesperre funktionieren. Der bisherige direkte Weg zum Lager endet reproduzierbar vor dem ersten Checkpoint an fünf Treffern aus dem feindlichen Kreuzfeuer. Jason stirbt; die laufende Mission setzt ohne zweiten Prozess automatisch am Missionsanfang fort. Derselbe Test setzt danach im selben Level fort.

Die Steuerung läuft im wiederholbaren zweiten Versuch zum vorhandenen Park-Slope-Revolver-Pickup, nimmt den Revolver zu Fuß auf und wählt ihn per regulärem Waffenplatz-Eingang. Geducktes Zielen und Schießen erfolgen ausschließlich per Aim-, Look- und Fire-Eingaben. Jede Wache wird mit einer beobachteten Kugel ausgeschaltet (3 Schuss, 3 bestätigte Treffer). Kein KI-Schaden-Skalierungs-Override, Godmode, Positionssprung oder Spielstandseingriff während Brooklyn.

Jason sammelt die Ware mit `interact`, lädt sie beim regulären Enter-Taste-Drücken automatisch in ein geparktes Taxi und fährt bei normal aktivem Wanted-System zur Käuferzone. Der Käufer-Dialog erscheint vor der Abrechnung. Nach dem Gespräch mit Buyer und Jason erfolgen genau ein Abschluss und $3.000; Profil 2 enthält danach sieben Story-IDs und $7.500. Der Speicherbeleg prüft Weltformat, JSON-Payload-Prüfsumme, vollständigen Storystand, Bargeld, laufende Revolvermunition, Käufernähe, unberührten LA-Stand und fehlende temporäre bzw. M01-Datei. Nach dem Aussteigen zeigt der nächste Marker M08 Production. Ein zusätzlicher Godot-Prozess lädt Profil 2 erneut per Tastatureingabe, stellt die verbrauchte Munition her und bietet M08 bei unverändertem Verkaufsspielstand an.

## Belege

- Godot `4.7.2.stable.official.ed1daf0bf`; `--headless --fixed-fps 60`, `UW_RNG_SEED=56`, normale Schwierigkeit. Ursprung: Kopie der vom Auftrag genannten M06-Dateien, keine Änderungen an der Quelle.
- Positiv: `res://Tests/tools/ny_m07_stash.gd` · **29/29** `[GPTEST][PASS]`, null `[FAIL]`, Exit 0. Log: `/tmp/opencode/uw-story-948aa62e/Tests/logs/m07-56/checksum.log`.
- Der letzte identische Wiederholungslauf auf dem aktuellen Arbeitsstand (`repro.log`) endete mit Exit 1 und einem FAIL: Das Taxi blieb bei `(-29.84661, 0.000051, 86.17915)` an einem dynamischen Verkehrshindernis stehen, bevor die Käuferzone erreicht wurde. Der Lauf hatte bis dahin alle M06-, Dre-, Neustart-, Pickup-, Kampf- und Ladeprüfungen bestanden. Das ist ein echter Verkehr/Kollisions-Blocker im regulären Fahrweg, kein Test-Override.
- Neustartfolge: Tod vor dem ersten Checkpoint, derselbe `MissionManager`, automatischer Neustart mit 100 HP, M07-Einstieg und Gespräch erneut durch Eingabe. Checkpoints nach Lager und Lieferung: `[2, 4]`.
- Prozesswechsel nach Verkauf: `-- --verify-sale` · **4/4** PASS, Exit 0; bestätigt den checksum-validen Profilspeicher, $7.500, sieben Story-IDs, Waffenvorrat und M08-Marker. Log: `/tmp/opencode/uw-story-948aa62e/Tests/logs/m07-56/final-continue.log`.
- Gegenprobe `UW_PLAYTHROUGH_SABOTAGE=1` (echte Interact-Eingabe am Paket): Exit 1, 1 FAIL am erwarteten Pickup. Gegenprobe `UW_PLAYTHROUGH_SABOTAGE=2` (Paket wird nicht in das Fahrzeug geladen): Exit 1, 1 FAIL an der erwarteten Ladebestätigung. Beide vorherigen Eingabeschritte und der Waffenkampf bestehen. Logs: `final-interact.log`, `final-autoload.log`.
- `--check-only` für beide M07-Testwerkzeuge und `git diff --check`: PASS.

## RTX-Aufnahme für Bärbel

Nicht auf dieser Arbeitsstation ausgeführt. Auf dem RTX-System zuerst den exakten Commit dieses Branches auschecken, dann:

```bash
source /opt/uw/kit/env.sh
repo=/absoluter/pfad/zum/worktree-am-uebergebenen-commit
run=$(mktemp -d /tmp/opencode/m07-rtx-XXXXXX)
cp /tmp/opencode/astra-ny43-pohCUq/save/campaign2_world_{la,ny}.json "$run/"
export UW_SAVE_DIR="$run" UW_RNG_SEED=56 UW_CAPTURE_DIR="$run/frames"
"$GODOT" --path "$repo/GodotProject" --windowed --resolution 1280x720 --fixed-fps 60 \
  --script res://Tests/tools/ny_m07_stash.gd
UW_SAVE_DIR="$run" "$GODOT" --headless --fixed-fps 60 --path "$repo/GodotProject" \
  --script res://Tests/tools/ny_m07_stash.gd -- --verify-sale
```

Der erste Prozess schreibt Standbilder entlang des echten Eingabelaufs nach `$run/frames` und protokolliert Godots Renderer-/Adapterangabe. Auf RTX mit dem Projekt-Renderer Forward Plus/Vulkan prüfen und in die Übernahme-Rückmeldung Renderer, RTX/GPU-Treiber und Bildbefund eintragen. Der zweite Prozess prüft Continue und den Verkaufsspielstand erneut.

## Grenzen und Übergabe

- Auf diesem Lauf keine GPU-Aufnahme, Bildprüfung oder FPS-Messung. Noch kein Gesamtgate und kein M01-/Wings-Regressionslauf; das Gesamtgate und Merge/Push liegen wie beauftragt bei der zentralen Leitung.
- Dateien in dieser Phase: `GodotProject/Tests/tools/ny_m07_walk.gd`, `GodotProject/Tests/tools/ny_m07_stash.gd`, dieser Bericht. Keine Änderungen an Mission, Missiondaten oder gemeinsam geführten Dokumenten.
- M07 per normaler Eingabe bis M08-Angebot und erneutem Prozessstart in den erfolgreichen Läufen `checksum.log`/`final.log` nachgewiesen; die letzte Wiederholung ist wegen des dynamischen Verkehrshindernisses nicht reproduzierbar grün. RTX-Bildbefund, Gesamtgate und eine Gameplay-Korrektur für diesen Fahrblocker bleiben offen. Kein Produktions- oder Abnahmestatus behauptet.
