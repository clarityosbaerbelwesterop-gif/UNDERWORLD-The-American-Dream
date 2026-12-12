# Bericht T-PROP-02 – Hero-Bake auf 21 Props

**Stand:** 2026-12-11 · **Branch:** `arena/4e4066a9-underworld-the-american-dream` · **Status:** IN PROGRESS / BLOCKED (visuelle Review offen) · **Draft-PR:** [#72](https://github.com/clarityosbaerbelwesterop-gif/UNDERWORLD-The-American-Dream/pull/72) · **Merge-Freigabe:** NEIN

Die Gold-Bar-UV-Korrektur und der Produktionsauflösungs-Build-/Release-Gate-Lauf für alle 21 Hero-Props bestehen in GitHub-CI; die UV-Overlap-Grenze bleibt unverändert bei 35 %. Der aktuelle CI-Lauf `48893176020` auf `96c1a92` bestand zusätzlich alle 21 Vierwinkel-Cycles-Captures und den gehärteten API-Fallback. Kontaktbogen (8 Chunks) und Gold-Bar-Detail (2 Chunks) wurden vollständig aus den Check-Annotations rekonstruiert und als gültige JPEGs geprüft; der Sandbox-Download des zusätzlichen Artefakts `ci-143` endet weiterhin mit EOF. Eine reine Thumbnail-Sanity-Ansicht zeigt alle 21 Props und beim Gold Bar Goldmaterial sowie die obere Label-Fläche, ersetzt aber keine unabhängige Kunstfreigabe. Menschliche Art Review bleibt offen; kein Asset wird als production-ready erklärt.

## Übernommener Umfang

Die Änderungen aus dem WIP `35079cae508668993c6b56c87c5488eba5c4e011` wurden auf den aktiven Branch übertragen und auf die aktuelle `main`-Basis begrenzt:

- `build_props.py`: explizite Hero-Bake-Konfiguration für die 21 Props und ein `UWP_HERO_BAKE=0`-Opt-out.
- `hero_bake.py`: Materialindizes vor dem Materialtausch sichern und wiederherstellen; Emissive- und `uw_keep`-Materialien samt zugehörigen Flächen/UVs erhalten.
- `weapons/baker.py`: `correct_aspect` für quadratische Bake-Atlanten steuerbar machen; der Hero-Bake fordert `False` an.
- `kit.py`: `bm.normal_update()` vor UV-Projektion; Lackmaterialien für Kantenabrieb markieren; Labelmaterialien mit `uw_keep` kennzeichnen.
- `scene.py`: UV-Überlappung materialweise statt über verschieden texturierte Materialslots hinweg messen.
- `run_tests.sh`: schnelle repräsentative Builds/Gates für Hydrant, Straßenschild, Ampel, Goldbarren und Weste; zusätzlich frischer Produktionsauflösungs-Build/Gate für alle 21 Props, Bake-Record-/Quellasset-Assertions, Gold-Bar-UV-/GLB-Prüfungen sowie UV-Overlap-Regression und Sabotage-Test.

Die Implementierungsbeschreibung ist für sich kein Laufzeitnachweis. Der aktuelle CI-Lauf `48826330622` auf `9b6c1c8` belegt die Tests und frischen Builds; Ergebnisse und verbleibende Review-Lücken stehen im Abschnitt **Verifikation in dieser Sitzung**.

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

Damit sind **20/21 alte Sidecars PASS und 1/21 FAIL**. Der Gold-Bar-Fehler dieser historischen Sidecars wurde mit dem Rezeptfix behoben; spätere frische CI-Läufe bestehen den Gold-Bar-Gate und Run `48826330622` gated alle 21 Props in Produktionsauflösung. Die alten Sidecars dürfen nicht als aktueller Gate-Status übernommen werden.

## Verifikation in dieser Sitzung

- **PASS, aktuell:** GitHub-CI Run `48893176020` auf `96c1a9221946e67697c31d16950e3f7cc8fe51b3` endete `success` in 35m12s. `Tests/run_all.sh`, alle 21 Produktionsauflösungs-Gates, Linux-Export/Boot, Forward-Plus-Review-Shots, die dedizierten Vierwinkel-Prop-Captures, der Annotation-Limit-Preflight und Artifact-Upload liefen erfolgreich. Run `48885478380` auf `9f8e118` bestand die technischen Gates/Captures ebenfalls, hatte aber den unten beschriebenen unvollständigen API-Fallback. Der ältere Vollauflösungs-Lauf `48826330622` auf `9b6c1c8` bleibt ebenfalls **PASS**.
- Der Testpfad baut alle 21 `HERO_GATE_ASSETS` mit `UWP_HERO_BAKE=1 UWP_HERO_FAST=0`, prüft 21 Bake-Records und Quellassets und führt für jedes Asset das Release-Gate aus. Produktionskonfiguration: 1024² Exportauflösung mit 2048² Supersampling/AO-Einstellungen. Die Fast-Mode-Repräsentanten bleiben ergänzende Schnelltests, kein Ersatz für den All-21-Produktionslauf.
- Gold-Bar-Produktionsprüfungen decken 1024² Bake-Map-Größe, UV-Overlap/Materialslots, Label-/Stempel-Aspect und GLB-Flächenmaterialzuordnung ab. Die bestehende 35%-Overlap-Grenze ist unverändert; weder wurde der Grenzwert angehoben noch ein Gate umgangen.
- **API-Images verfügbar, unabhängige Review offen:** Run `48885478380` auf `9f8e118` zeigte den Fallback-Fehler: GitHub gab nur die Kontakt-Chunks `01_OF_12` bis `10_OF_12` aus und ließ Gold Bar weg. Fix in `96c1a92`: API-Kontaktbild ≤22.800 Bytes, Gold Bar ≤5.700 Bytes; 3.800 Zeichen pro Chunk, höchstens 10 Notices, im Capture-Testpfad vorab geprüft. Run `48893176020` bestätigte 8/8 Kontakt- und 2/2 Gold-Bar-Chunks (alle ≤3.800 Zeichen); die API-Daten wurden bytegenau decodiert und beide JPEGs erfolgreich validiert. Ergebnisse: Kontaktbogen 384×693 / 21.491 Bytes, Gold-Bar-Detail 504×350 / 5.676 Bytes. Artifact `ci-143` (ID `16582220930`, 13.562.591 Bytes) ist gelistet, sein Blob-Download endet aus der Sandbox mit EOF.
- **Visuelle Thumbnail-Sanity, keine Kunstfreigabe:** Der Kontaktbogen zeigt 21/21 Props; im Gold-Bar-Detail sind Goldoberfläche und obere Label-Fläche vorhanden. Auf diesen komprimierten Ansichten ist kein offensichtlicher Render-/Materialausfall erkennbar, aber sie ersetzen weder die volle Auflösung noch eine unabhängige Art Review. Unabhängige Bewertung/Approve oder konkrete Revisionen bleibt offen.
- **PASS, lokal statisch/synthetisch:** `git diff --check`, Bash-Syntaxprüfung und Python-Bytecode-Kompilierung; synthetischer Kontaktbogen-/Gold-Bar-Test erzeugte 10/10 API-Notices, längste Nachricht 3.800/4.096 Zeichen, beide JPEGs bytegenau aus den Chunks rekonstruierbar. Dies ist kein echter Render-/Art-Review-Nachweis.

- **FAIL in GitHub-CI:** Run `48811908233` auf Commit `8d1661a` verwendete Blender 5.2.4, Godot 4.7.2 und LFS erfolgreich, bestand den Pipeline-Smoke-Test, scheiterte aber am frisch gebauten Gold Bar: `UV_OVERLAP` **70,56 % > 35 %**.
- Die Diagnose des echten Hero-Bake-`.blend` lokalisierte den Fehler: Bake-Slot 0 (`M_SM_Prop_GoldBar`) = **0,26 %** Overlap; Keep-Label-Slot 1 (`M_Prop_Prop_GoldBar_Labels`) = **100 %**, 12 Dreiecke. Das alte Rezept legte sechs dünne Boxflächen auf dasselbe Label-Atlas-Rechteck. Die material-scoped Messung arbeitet erwartungsgemäß; das Label-Stacking innerhalb desselben Slots ist der Gate-Fehler.
- Rezeptfix in `e932ad9`: dünne Stempel-Backing-Box aus gebackenem Gold-Material, nur eine erhöhte Top-Quad-Fläche mit Labeltextur. `inspect_prop_uv.py` prüft den **tatsächlich gebackenen** Gold Bar (Slots/Overlap, quadratische Bake-Maps, 4:1 Stempel-UV- und Label-Texelverhältnis) und hat einen absichtlichen Slot-Merge als Negativkontrolle.
- **PASS in GitHub-CI:** Run `48815361621` auf `e932ad9` meldet den gesamten `Tests/run_all.sh`-Merge-Gate erfolgreich. Damit bestanden der frische Gold-Bar-Build und -Gate, die asset-spezifischen UV-/Aspect-Assertions samt Sabotage, GLB-Prüfungen, Linux-Export/Boot und Forward-Plus-Review-Shots. Das CI-Artefakt `ci-137` wurde gelistet, aber Download scheiterte mit EOF am Actions-Blob-Host; automatisierte Render wurden deshalb nicht visuell abgenommen.
- Der frühere ungebakete `test_goldbar_uv_aspect.py`-Test maß für `correct_aspect=True` Overlap **0,0000** und reproduzierte weder das Gate-Problem noch einen Aspect-Fehler; er wurde gelöscht. Er wird nicht als bestandenes Regressionsevidenz gewertet.
- CI `48818708218` auf `92f418b` erneut **PASS**: `Tests/run_all.sh` baute alle 21 Hero-Props frisch im Fast-Modus (256², 4 AO-Samples), gated alle 21 und bestand auch die Gold-Bar-Negativkontrolle. Linux-Export/Boot und Forward-Plus-Shots ebenfalls **PASS**. Dies ist eine frische technische Fast-Bake-/Gate-Runde, keine Produktionsauflösung.
- Run `48805173656` hatte zusätzlich die fehlerhafte alte Regression/Sabotage; er ist durch die nachfolgenden Messungen überholt. Der Download von `ci-137` scheiterte am Actions-Blob-Host (EOF); `ci-139` ist über die API gelistet, sein Inhalt wurde nicht geöffnet.
- **Noch nicht verifiziert:** persistente Übernahme/Archivierung der erzeugten Produktions-Bake-/Exportdaten außerhalb des CI-Scratch-Verzeichnisses. Die API-Thumbnails wurden nur auf offensichtliche Render-/Materialausfälle gesichtet; eine unabhängige Kunstfreigabe steht aus.
- **Lokal blockiert:** `./Tests/run_all.sh` stoppt im Toolchain-Preflight vor der Testausführung; Blender, Godot, Git LFS und ein Python mit `numpy + scipy + soundfile` fehlen in dieser Sandbox. Der Runtime-Nachweis stammt daher aus CI.

## Assets und visuelle Prüfung

- Im Arbeitsbaum wurden keine `.blend`-, `.glb`- oder Bilddateien geändert. GitHub-CI erzeugte frische Produktionsauflösungs-Builds/Gate-Exporte für alle 21 Hero-Props im Scratch-Verzeichnis; sie wurden nicht als Produktionsassets übernommen oder committed. Die Laufzeit-Prüfung ist belegt, die dauerhafte Asset-Übergabe ist ein separater offener Schritt.
- Die Gold-Bar-`.blend`-, `.glb`- und Preview-Dateien im WIP-Commit sind Git-LFS-Pointer. Git LFS ist lokal nicht verfügbar; die tatsächlichen WIP-Quelldaten konnten hier nicht gelesen werden. CI konnte LFS wiederherstellen und den Generator frisch in einem Scratch-Repo ausführen; der gefixte repräsentative Gold-Bar-Export bestand in `48815361621`.
- CI Run `48893176020` hat den Capture-Pfad erneut ausgeführt: 21 einzelne Vierwinkel-Renders, voller Kontaktbogen und Upload unter `ci_prop_shots/`. Der API-Fallback ist jetzt vollständig; 8 Kontakt- plus 2 Gold-Bar-Chunks wurden aus dem Check-Annotations-API rekonstruiert. Der Sandbox-Blob-Download von `ci-143` endet mit EOF.
- Die erzeugten API-Thumbnails wurden auf offensichtliche Render-/Materialausfälle gesichtet; die Auflösung reicht nicht für eine umfassende Kunstfreigabe. `Docs/Reports/renders_prop02/before_after.jpg` bleibt **nicht verifiziert**. Es gibt noch keine unabhängige Art Review.
- `ci-141` war nur der allgemeine M01-Phase-8-Lauf; das Artefakt konnte aus der Sandbox nicht geladen werden. `ci-142` war das erste Prop-Artefakt; der API-Fehler dieses Laufs wurde durch den vollständigen Fallback in `ci-143` behoben.
- Keine unabhängige Kunstfreigabe und keine GPU-Abnahme. GPU-Leistung wurde nicht gemessen.

## Offen vor Review

1. Unabhängige Art Review des 21-Prop-Kontaktbogens und des Gold-Bar-Details dokumentieren (Approve oder konkrete Revisionen); für Detailfragen nach Möglichkeit das vollständige Actions-Artefakt `ci-143` in der GitHub-UI öffnen, da der Blob-Download aus der Sandbox nicht erreichbar ist.
2. Prüfen, ob die Produktions-Bake-/Exportdaten außerhalb des CI-Scratch-Verzeichnisses dauerhaft gesichert werden müssen; falls ja, separat sichern und referenzieren.
3. Bis Art Review und erforderliche Revisionen abgeschlossen sind, alle 21 Hero-Props WIP/REJECT lassen und Draft-PR #72 offen halten. Nach Revisionen betroffene Builds/Gates/Captures erneut ausführen; kein `PRODUCTION-READY`-Status oder Merge vorher.


## Scope-Abgrenzung

`T-BLDG-03` (ShopStucco/GarageM01) wurde nicht übernommen oder geändert. Gebäudequellen, LFS-Binärassets, Reports und Captures bleiben aus diesem Task ausgeschlossen und müssen separat behandelt werden. Keine Merge-Freigabe.
