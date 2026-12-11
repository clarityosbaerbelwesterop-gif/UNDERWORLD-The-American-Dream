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
- Rezeptfix in `e932ad9`: dünne Stempel-Backing-Box aus gebackenem Gold-Material, nur eine erhöhte Top-Quad-Fläche mit Labeltextur. `inspect_prop_uv.py` prüft den **tatsächlich gebackenen** Gold Bar (Slots/Overlap, quadratische Bake-Maps, 4:1 Stempel-UV- und Label-Texelverhältnis) und hat einen absichtlichen Slot-Merge als Negativkontrolle.
- **PASS in GitHub-CI:** Run `48815361621` auf `e932ad9` meldet den gesamten `Tests/run_all.sh`-Merge-Gate erfolgreich. Damit bestanden der frische Gold-Bar-Build und -Gate, die asset-spezifischen UV-/Aspect-Assertions samt Sabotage, GLB-Prüfungen, Linux-Export/Boot und Forward-Plus-Review-Shots. Das CI-Artefakt `ci-137` wurde gelistet, aber Download scheiterte mit EOF am Actions-Blob-Host; automatisierte Render wurden deshalb nicht visuell abgenommen.
- Der frühere ungebakete `test_goldbar_uv_aspect.py`-Test maß für `correct_aspect=True` Overlap **0,0000** und reproduzierte weder das Gate-Problem noch einen Aspect-Fehler; er wurde gelöscht. Er wird nicht als bestandenes Regressionsevidenz gewertet.
- CI `48818708218` auf `92f418b` erneut **PASS**: `Tests/run_all.sh` baute alle 21 Hero-Props frisch im Fast-Modus (256², 4 AO-Samples), gated alle 21 und bestand auch die Gold-Bar-Negativkontrolle. Linux-Export/Boot und Forward-Plus-Shots ebenfalls **PASS**. Dies ist eine frische technische Fast-Bake-/Gate-Runde, keine Produktionsauflösung.
- Run `48805173656` hatte zusätzlich die fehlerhafte alte Regression/Sabotage; er ist durch die nachfolgenden Messungen überholt. Der Download von `ci-137` scheiterte am Actions-Blob-Host (EOF); `ci-139` ist über die API gelistet, sein Inhalt wurde nicht geöffnet.
- **NICHT VERIFIZIERT:** Produktionsauflösungs-Bakes/Gates für alle 21, vollständige Produktions-Bake-/Exportdaten und visuelle menschliche Prüfung der Prop-Captures.
- **BLOCKIERT lokal:** `./Tests/run_all.sh` wurde gestartet und im Toolchain-Preflight abgebrochen, bevor Tests starten konnten: Blender fehlt unter `/workspace/tools/blender/blender`; außerdem fehlt ein Python mit `numpy + scipy + soundfile`.
- `Tests/run_all.sh` meldete zuletzt in CI `48818708218` erfolgreich; der lokale Start bleibt wegen fehlender Blender-/Python-Toolchain blockiert. Der Fast-Mode frischte alle 21 Rezept-Builds/Gates auf; finale Auflösungs-Bakes und menschliche Sichtprüfung der Captures bleiben offen.

## Assets und visuelle Prüfung

- Im Arbeitsbaum wurden keine `.blend`-, `.glb`- oder Bilddateien geändert. GitHub-CI hat temporäre Fast-Bake-Test-Builds und Gate-Exporte aller 21 Hero-Props im Scratch-Verzeichnis erzeugt; sie wurden nicht übernommen oder als Produktionsassets committed.
- Die Gold-Bar-`.blend`-, `.glb`- und Preview-Dateien im WIP-Commit sind Git-LFS-Pointer. Git LFS ist lokal nicht verfügbar; die tatsächlichen WIP-Quelldaten konnten hier nicht gelesen werden. CI konnte LFS wiederherstellen und den Generator frisch in einem Scratch-Repo ausführen; der gefixte repräsentative Gold-Bar-Export bestand in `48815361621`.
- Ein aktuelles Prop-Vorher/Nachher-Capture und `Docs/Reports/renders_prop02/before_after.jpg` sind **nicht verifiziert**. Kein Prop-Render wurde von mir angesehen oder visuell abgenommen.
- Keine GPU-Abnahme. Ich habe keine Prop-Captures angesehen; GPU-Leistung wurde nicht gemessen.

## Offen vor Review

1. Kompatible Blender-5.2.4-Toolchain, erforderliche Python-Pakete und erreichbare LFS-Assets bereitstellen.
2. Eine oder mehrere Produktionsauflösungs-Bakes (ausgehend vom Gold Bar) mit voller Konfiguration `out_size=1024`, Supersampling/AO und frischem Gate validieren; dann den realistischen Umfang/Parallelismus für alle 21 festlegen.
3. Danach alle 21 Props mit der Produktionskonfiguration frisch bauen und einzeln gaten; Gate-Fehler beheben und echte Bake-/Exportdaten sichern.
4. `Tests/run_all.sh` war nach dem Fast-All-21-Sweep in CI `48818708218` **PASS**; nach Änderungen an Produktions-Bake/Testpfaden erneut ausführen.
5. Vorher/Nachher-Renders erzeugen und ansehen; anschließend Bericht, echte Bake-/Exportdaten, Renderkontaktblatt sowie `TASK_BOARD.md` und `DEVELOPMENT_LOG.md` aktualisieren.
6. Unabhängige Kunstbewertung und Phase-8-Aufnahmen bleiben separat offen. Bis dahin bleiben alle Hero-Assets WIP/REJECT; kein `PRODUCTION-READY`-Status.

## Scope-Abgrenzung

`T-BLDG-03` (ShopStucco/GarageM01) wurde nicht übernommen oder geändert. Gebäudequellen, LFS-Binärassets, Reports und Captures bleiben aus diesem Task ausgeschlossen und müssen separat behandelt werden. Keine Merge-Freigabe.
