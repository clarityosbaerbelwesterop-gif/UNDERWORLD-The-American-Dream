# T-SYNC-02 · M07 nach dem M06-Abschluss · 19.12.2026, 19:30 MEZ

**Teilprüfung ab `f9252cdb`, Neustart-Test `31dd25e1`.** Je Lauf ein frischer Godot-4.7.2-Prozess, eigene Kopie beider Profil-2-Dateien aus `fixed-walk` (echter M06-Abschluss). Hauptmenü → Enter → ↓ → Enter. Nur reguläre Eingaben, Verkehr aktiv, Schaden ×1, keine Positions- oder Spielstandsvorgaben im Test. Kamera und HUD anhand des Spielzustands geprüft, keine Bildprüfung.

`ny_m07_walk.gd` (14 Prüfungen):

1. `campaign2_world_ny` lädt an der Taxigarage `(76.175, 0.160, 182.864)` mit 4.500 Dollar und sechs Abschlüssen bis M06. Marker M07 bei `(-79, 0.16, -70)`. Weg X/Z: `76/168` → `-84/168` → `-84/-70` → Marker. In derselben Welt startet `M07_Brooklyn` bei `(-81.237, 0.001, -70.169)`: „Meet Dre on the Flatbush corner.“
2. Bei `(-78.237, 0.161, -73.078)` löst `Area_Dre` die Dialogkamera bei `(-73.848, 1.961, -71.532)` aus. Balken an, Eingabe gesperrt, Sprecherfolge Dre → Jason → Dre. Danach Spielerkamera und Steuerung wieder aktiv, Balken aus, drei aktive Wachen, Auftrag „Hit the stash on Nostrand - take out the guards.“
3. Über `-84/-72` → `-84/84` → `-168/84` → `-168/106` → `-162/106`, ohne Gegenfeuer. Fünf Treffer durch Guard_1 und Guard_2, Tod bei `(-161.964, 0.161, 105.994)`. Vor dem ersten Kontrollpunkt (`-1`) startet dieselbe Mission automatisch am ersten Ziel bei `(-81.284, 0.001, -70.172)` mit 100 HP neu. Profil 2 enthält weiterhin die sechs Abschlüsse. Kein zusätzlicher Prozesswechsel beim Wiederbeleben.

**Grenze der Eingabeprüfung:** `ny_m07_stash.gd` geht ab Dre mit demselben Profil zum Lager und versucht den Kampf per Stick, Zielen und Feuer. Zwei Anläufe, beide vor Kontrollpunkt 2 gescheitert. Beim ersten starb Jason bei `(-168.643, 0.000, 91.867)` nach zwei Schüssen und zwei Treffern (Guard_1 noch 25 HP). Beim zweiten, etwas näher und mit anderer Zielauswahl, bei `(-167.994, 0.000, 94.559)` nach einem Schuss ohne Treffer. Trotz kleiner Winkelabweichung blieben elf Patronen im Magazin. Das belegt eine Grenze dieses Eingabetests, keinen nachgewiesenen Missionsfehler. Aufnahme, Verkauf und M07-Abschluss nicht erreicht. Kein dritter Versuch.

## Nachweis

Lokale Dateien unter `/tmp/opencode/astra-ny07-pCBhp4/`. Für jeden Aufruf eine **neue** Kopie von `start/` als `UW_SAVE_DIR` nehmen. Die `[M06]`-Wegmeldungen stammen aus der übernommenen Laufhilfe.

```bash
source /opt/uw/kit/env.sh
base=/tmp/opencode/astra-ny07-pCBhp4
run=$(mktemp -d "$base/replay.XXXXXX")
cp "$base"/start/campaign2_world_*.json "$run/"
UW_SAVE_DIR="$run" taskset -c 0,1 "$GODOT" --headless --fixed-fps 60 --path GodotProject --script res://Tests/tools/ny_m07_walk.gd
```

| Lauf | Exit | FAIL | Log |
|---|---:|---:|---|
| `ny_m07_walk.gd` | 0 | 0 | `guards.log` |
| `UW_STORY_SABOTAGE=1` | 1 | 1 | `negative.log`, Marker erreicht, M07 startet nicht |
| `ny_m07_stash.gd` Vorversion, Z 92 | 1 | 1 | `progress.log`, 12 PASS |
| `ny_m07_stash.gd` zweiter Versuch, Z 94,5 | nicht erfasst¹ | 1 | `stash.log`, 12 PASS, `RESULT: FAIL (1)` |

¹ Serverneustart: Der zweite Godot-Prozess schrieb das Ergebnis, der Aufrufer verlor den Exitcode. Keine `ERROR:`-Zeilen in den vier Logs. Beide Werkzeuge liegen unter `res://Tests/tools/`, außerhalb des Gesamtgates. Für die Kampfvariante oben nur den Skriptnamen wechseln.

## DRAFT · Bärbels Abstimmung 19:25 MEZ · keine Kanonfestlegung

- **Dealer:** Erst nach M08 am separaten Nebenmarker im Bodega-Umfeld: `dealer_01` Weed-Dealer kennenlernen → `dealer_02` einen Engpass bei Gang-Laboren lösen → `dealer_03` ersten Vertriebsauftrag abschließen. Erst alle drei öffnen `gang_ops` für wiederholbare Handelsaufträge. So bleiben Dres erstes Netz und der Verkauf in M07 sowie Produktion und 80/20-Abmachung in M08 der Hauptgeschichte vorbehalten.
- **Wagen:** Ab M06 eigener Einstieg am Garagenhof, getrennt von der Taxischicht: `garage_01` Wagen bergen → `garage_02` seltenes Modell finden und unbeschädigt zurückbringen → `garage_03` Sonderwagen überführen. Erst alle drei öffnen `special_garage` für den Zugriff auf Sonderwagen. Bei Totalschaden nur die aktuelle Etappe wiederholen.
- **Anschluss:** Beide Reihen optional im selben Profil über `SideJobManager`, eigene Fortschritts-IDs außerhalb von `story_done`. Nur im freien Spiel starten; M09 hat Vorrang, keine Übernahme von Crew, Flucht oder Fahndung. Eigene Auftragsfahndung, bei Scheitern keine Freischaltung, abgeschlossene Etappen behalten.
