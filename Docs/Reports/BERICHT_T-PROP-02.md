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
- **FAIL in GitHub-CI:** Run `48811908233` auf Commit `8d1661a` verwendete Blender 5.2.4, Godot 4.7.2 und LFS erfolgreich, bestand den Pipeline-Smoke-Test, scheiterte aber am frisch gebauten Gold Bar: `UV_OVERLAP` **70,56 % > 35 %**.
- Die Diagnose des echten Hero-Bake-`.blend` lokalisierte den Fehler: Bake-Slot 0 (`M_SM_Prop_GoldBar`) = **0,26 %** Overlap; Keep-Label-Slot 1 (`M_Prop_Prop_GoldBar_Labels`) = **100 %**, 12 Dreiecke. Das alte Rezept legte sechs dünne Boxflächen auf dasselbe Label-Atlas-Rechteck. Die material-scoped Messung arbeitet erwartungsgemäß; das Label-Stacking innerhalb desselben Slots ist der Gate-Fehler.
- Lokaler Rezeptfix: dünne Stempel-Backing-Box aus dem gebackenen Gold-Material, nur eine erhöhte Top-Quad-Fläche mit Labeltextur. Dazu prüft `inspect_prop_uv.py` jetzt den **tatsächlich gebackenen** Gold Bar (Slots/Overlap, quadratische Bake-Maps, 4:1 Stempel-UV- und Label-Texelverhältnis) und bietet einen Slot-Merge-Negativtest. Diese Änderungen sind noch nicht durch Blender/CI gelaufen.
- Der frühere ungebakete `test_goldbar_uv_aspect.py`-Test maß für `correct_aspect=True` Overlap **0,0000** und reproduzierte weder das Gate-Problem noch einen Aspect-Fehler; er wurde gelöscht. Er wird nicht als bestandenes Regressionsevidenz gewertet.
- Run `48805173656` hatte zusätzlich die fehlerhafte alte Regression/Sabotage; er ist durch die nachfolgenden Messungen überholt. Der Rohlog-/Artefakt-Download scheiterte am nicht erreichbaren Actions-Blob-Host.
- **NICHT VERIFIZIERT:** alle 21 frischen Prop-Gates, eine vollständige Bake-/Exporttabelle und visuelle Prüfung der Prop-Captures.
- **BLOCKIERT lokal:** `./Tests/run_all.sh` wurde gestartet und im Toolchain-Preflight abgebrochen, bevor Tests starten konnten: Blender fehlt unter `/workspace/tools/blender/blender`; außerdem fehlt ein Python mit `numpy + scipy + soundfile`.
- Es gibt weiterhin kein `RUN_ALL: PASS`; die Suiten nach dem Pipeline-Tooltest sind nicht als bestanden belegt. Die CI-Diagnose lief auf dem vorherigen Commit; der neue Rezeptfix und die asset-spezifische Regression warten auf einen frischen Lauf.

## Assets und visuelle Prüfung

- Im Arbeitsbaum wurden keine `.blend`-, `.glb`- oder Bilddateien geändert. GitHub-CI hat temporäre Test-Builds der repräsentativen Props in seinem Scratch-Verzeichnis erzeugt; sie wurden nicht übernommen oder als Assets committed.
- Die Gold-Bar-`.blend`-, `.glb`- und Preview-Dateien im WIP-Commit sind Git-LFS-Pointer. Git LFS ist lokal nicht verfügbar; die tatsächlichen WIP-Quelldaten konnten hier nicht gelesen werden. Die CI konnte ihre LFS-Assets wiederherstellen, hat den Gold-Bar-Test aber nicht bestanden.
- Ein aktuelles Prop-Vorher/Nachher-Capture und `Docs/Reports/renders_prop02/before_after.jpg` sind **nicht verifiziert**. Kein Prop-Render wurde von mir angesehen oder visuell abgenommen.
- Keine GPU-Abnahme. Ich habe keine Prop-Captures angesehen; GPU-Leistung wurde nicht gemessen.

## Offen vor Review

1. Kompatible Blender-5.2.4-Toolchain, erforderliche Python-Pakete und erreichbare LFS-Assets bereitstellen.
2. Den neuen Test am hero-gebaketen Gold Bar plus absichtlichem Slot-Merge-Sabotage-Lauf in CI ausführen; Normalfall muss bestehen, Negativkontrolle muss am UV-Overlap-Gate scheitern. Quadrat-/4:1-Aspect-Assertions müssen ebenfalls bestehen.
3. Die fünf repräsentativen Prop-Builds einschließlich GLB-Materialzuordnung ausführen; danach alle 21 Props frisch bauen und einzeln durch das Gate führen. Falls Gold Bar oder weitere Slots/UVs scheitern, die Ursache korrigieren.
4. Vollständiges `Tests/run_all.sh` in einem **frischen Worktree** ausführen und `RUN_ALL: PASS` belegen.
5. Vorher/Nachher-Renders erzeugen und ansehen; anschließend Bericht, echte Bake-/Exportdaten, Renderkontaktblatt sowie `TASK_BOARD.md` und `DEVELOPMENT_LOG.md` aktualisieren.
6. Unabhängige Kunstbewertung und Phase-8-Aufnahmen bleiben separat offen. Bis dahin bleiben alle Hero-Assets WIP/REJECT; kein `PRODUCTION-READY`-Status.

## Scope-Abgrenzung

`T-BLDG-03` (ShopStucco/GarageM01) wurde nicht übernommen oder geändert. Gebäudequellen, LFS-Binärassets, Reports und Captures bleiben aus diesem Task ausgeschlossen und müssen separat behandelt werden. Keine Merge-Freigabe.
