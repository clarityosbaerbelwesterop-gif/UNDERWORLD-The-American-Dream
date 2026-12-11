# Bericht T-PROP-02 – Hero-Bake auf 21 Props

**Stand:** 2026-12-11 · **Branch:** `arena/4e4066a9-underworld-the-american-dream` · **Status:** IN PROGRESS / BLOCKED · **Draft-PR:** [#72](https://github.com/clarityosbaerbelwesterop-gif/UNDERWORLD-The-American-Dream/pull/72) · **Merge-Freigabe:** NEIN

Dieser Bericht protokolliert eine unvollständige Übernahme. Die Codeänderungen sind noch nicht mit Blender ausgeführt worden; kein Asset wird hiermit als bestanden oder production-ready erklärt.

## Übernommener Umfang

Die Änderungen aus dem WIP `35079cae508668993c6b56c87c5488eba5c4e011` wurden auf den aktiven Branch übertragen und auf die aktuelle `main`-Basis begrenzt:

- `build_props.py`: explizite Hero-Bake-Konfiguration für die 21 Props und ein `UWP_HERO_BAKE=0`-Opt-out.
- `hero_bake.py`: Materialindizes vor dem Materialtausch sichern und wiederherstellen; Emissive- und `uw_keep`-Materialien samt zugehörigen Flächen/UVs erhalten.
- `weapons/baker.py`: `correct_aspect` für quadratische Bake-Atlanten steuerbar machen; der Hero-Bake fordert `False` an.
- `kit.py`: `bm.normal_update()` vor UV-Projektion; Lackmaterialien für Kantenabrieb markieren; Labelmaterialien mit `uw_keep` kennzeichnen.
- `scene.py`: UV-Überlappung materialweise statt über verschieden texturierte Materialslots hinweg messen.
- `run_tests.sh`: repräsentative Builds/Gates für Hydrant, Straßenschild, Ampel, Goldbarren und Weste; zusätzlich GLB-Prüfungen für Label- und Emissive-Flächen sowie ein eigener UV-Overlap-Regressions- und Sabotage-Test.

Das ist eine Implementierungsbeschreibung, kein Laufzeitnachweis. Die betreffenden Tests und Builds sind in dieser Umgebung nicht ausgeführt worden.

## Befund aus den vorhandenen WIP-Sidecars

Die Gate-Berichte wurden ausschließlich aus dem Git-Objekt `35079ca` gelesen. Sie sind **keine frischen Exporte vom aktiven Branch**.

| Prop-ID | Sidecar in `35079ca` |
|---|---|
| `SM_LA_TrafficLight` | PASS (alt, nicht frisch verifiziert) |
| `SM_LA_Hydrant` | PASS (alt, nicht frisch verifiziert) |
| `SM_LA_TrashCan` | PASS (alt, nicht frisch verifiziert) |
| `SM_LA_BusStop` | PASS (alt, nicht frisch verifiziert) |
| `SM_LA_Dumpster` | PASS (alt, nicht frisch verifiziert) |
| `SM_LA_PhoneBooth` | PASS (alt, nicht frisch verifiziert) |
| `SM_LA_NewspaperBox` | PASS (alt, nicht frisch verifiziert) |
| `SM_LA_ParkingMeter` | PASS (alt, nicht frisch verifiziert) |
| `SM_LA_StreetSign` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_CashBundle` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Phone` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_GoldBar` | **FAIL** – `UV_OVERLAP`, 99,8 % bei einer Grenze von 35 % |
| `SM_Prop_DrugBrick` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Duffel` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Barrel` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Pallet` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Toolbox` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Workbench` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Vest_Light` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Vest_Heavy` | PASS (alt, nicht frisch verifiziert) |
| `SM_Prop_Helmet_Tactical` | PASS (alt, nicht frisch verifiziert) |

Damit sind **20/21 alte Sidecars PASS und 1/21 FAIL**. Der Gold-Bar-Fehler bleibt offen, bis ein neuer Build mit dem korrigierten UV-Pfad erzeugt und das Gate bestanden hat. Die 21 Sidecars dürfen nicht als aktueller Gate-Status übernommen werden.

## Verifikation in dieser Sitzung

- **PASS:** `git diff --check`.
- **PASS:** Bash-Syntaxprüfung für `Tests/run_all.sh`, `Tests/check_toolchain.sh` und `Tools/underworld_pipeline/tests/run_tests.sh`.
- **PASS:** Python-Bytecode-Kompilierung der geänderten Pipeline-Module.
- **FAIL in GitHub-CI:** Blender-basierte Gold-Bar-UV-Regression, ihr Sabotage-Lauf und das frische Gold-Bar-Gate. Die Fehlerdetails sind unten festgehalten.
- **NICHT VERIFIZIERT:** alle 21 frischen Prop-Gates, eine vollständige Bake-/Exporttabelle und visuelle Prüfung der Prop-Captures.
- **BLOCKIERT lokal:** `./Tests/run_all.sh` wurde gestartet und im Toolchain-Preflight abgebrochen, bevor Tests starten konnten: Blender fehlt unter `/workspace/tools/blender/blender`; außerdem fehlt ein Python mit `numpy + scipy + soundfile`.
- **FAIL in GitHub-CI:** Run `48805173656` auf Commit `05d8f0c` verwendete erfolgreich Blender 5.2.4, Godot 4.7.2 und die CI-Toolchain, endete aber im Pipeline-Test mit drei Fehlerzeilen: Gold-Bar-Aspect-Regression, erwarteter Gold-Bar-Sabotage-Lauf und das frische Gold-Bar-Gate. Das Gate meldet einen Validierungsfehler; der genaue Issue-Code bzw. die gemessene Quote sind aus den verfügbaren Check-Annotationen nicht ersichtlich. Der Artefakt-/Rohlog-Download scheiterte am nicht erreichbaren Actions-Blob-Host. Diagnoseausgaben sind für den nächsten Lauf ergänzt.
- Der CI-Lauf liefert **kein** `RUN_ALL: PASS`; die Suiten nach dem Pipeline-Tooltest sind damit nicht als bestanden belegt.

## Assets und visuelle Prüfung

- Im Arbeitsbaum wurden keine `.blend`-, `.glb`- oder Bilddateien geändert. GitHub-CI hat temporäre Test-Builds der repräsentativen Props in seinem Scratch-Verzeichnis erzeugt; sie wurden nicht übernommen oder als Assets committed.
- Die Gold-Bar-`.blend`-, `.glb`- und Preview-Dateien im WIP-Commit sind Git-LFS-Pointer. Git LFS ist lokal nicht verfügbar; die tatsächlichen WIP-Quelldaten konnten hier nicht gelesen werden. Die CI konnte ihre LFS-Assets wiederherstellen, hat den Gold-Bar-Test aber nicht bestanden.
- Ein aktuelles Prop-Vorher/Nachher-Capture und `Docs/Reports/renders_prop02/before_after.jpg` sind **nicht verifiziert**. Kein Prop-Render wurde von mir angesehen oder visuell abgenommen.
- Keine GPU-Abnahme; Render- und Engine-Bilder sind nicht gehört/gesehen/gemessen worden und werden nicht als geprüft behauptet.

## Offen vor Review

1. Kompatible Blender-5.2.4-Toolchain, erforderliche Python-Pakete und erreichbare LFS-Assets bereitstellen.
2. UV-Regression einschließlich absichtlich sabotiertem Lauf ausführen; Regression muss ohne Fix fehlschlagen und mit Fix bestehen.
3. Die fünf repräsentativen Prop-Builds einschließlich GLB-Materialzuordnung ausführen; danach alle 21 Props frisch bauen und einzeln durch das Gate führen. Den Gold-Bar-Fehler beheben, falls er fortbesteht.
4. Vollständiges `Tests/run_all.sh` in einem **frischen Worktree** ausführen und `RUN_ALL: PASS` belegen.
5. Vorher/Nachher-Renders erzeugen und ansehen; anschließend Bericht, echte Bake-/Exportdaten, Renderkontaktblatt sowie `TASK_BOARD.md` und `DEVELOPMENT_LOG.md` aktualisieren.
6. Unabhängige Kunstbewertung und Phase-8-Aufnahmen bleiben separat offen. Bis dahin bleiben alle Hero-Assets WIP/REJECT; kein `PRODUCTION-READY`-Status.

## Scope-Abgrenzung

`T-BLDG-03` (ShopStucco/GarageM01) wurde nicht übernommen oder geändert. Gebäudequellen, LFS-Binärassets, Reports und Captures bleiben aus diesem Task ausgeschlossen und müssen separat behandelt werden. Keine Merge-Freigabe.
