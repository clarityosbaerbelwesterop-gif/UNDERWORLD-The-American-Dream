# UNDERWORLD – verbindliche Release-Reihenfolge

Stand: 20.12.2026, 21:50 MEZ · Eigentümer-Briefing Bärbel Westerop

Dieses Dokument beschreibt die Reihenfolge ab dem Fertigbau. Story, Erkundung, Nebenaufträge und Belohnungen bleiben eine gemeinsame Kampagnenwelt. Es gibt keinen separaten Free-Roam-Modus.

## Vorab: private Demo

Zuerst spielt Bärbel mit dem Controller vom Hauptmenü durch Los Angeles bis zur Ankunft in Brooklyn nach „Wings“. Der Spielstand bleibt im gewählten Profil. Die private Übertragung braucht einen eigenen Test für Bild, Ton, Controller, Verbindungsabbruch und Fortsetzen. Gleichzeitig entstehen drei echte Aufnahmen aus Godot für itch.io und Ko-fi: Mission, Stadt und Jason mit Fahrzeug, jeweils 1920 × 1080 oder größer, 16:9, PNG, ohne Anzeigen. Ablage: `Docs/Kickstarter/screenshots/`. Nach der Übergabe gehen die Arbeiten am Gesamtspiel direkt weiter. Für die Veröffentlichung auf jeder Plattform ist Bärbels ausdrückliche Freigabe nötig.

## 1. Fertigbau und Qualitätsgates

1. Banken, Alarm/Wanted/Flucht/Beute, Dealer-Reihe, Gang-Labore, Warenverkauf, Random-Aktivitäten, seltene Autos und alle tiefen Nebenreihen fertigstellen.
2. Hauptgeschichte bis M16, Speichern, UI, Eingaben, Audio, VFX, Animationen, Fahrzeuge, beide Städte und bekannte Regressionen prüfen.
3. Leistung auf zwei Ebenen nachweisen:
   - RTX 4090: Forward+ / Vulkan, 1920×1080, reale FPS, 1-%-Low, p95/p99, GPU-Zeit, Draw Calls, VRAM und lange Fahrstrecke.
   - PC auf PS5-Niveau: als Vergleichsgerät vorläufig Ryzen 7 3700X, RX 6700 mit 10 GB, 16 GB RAM und SSD. Die tatsächliche Konfiguration und Treiberversion angeben. Die 4090 kann diesen Nachweis auch mit eingeschränkten Einstellungen nicht ersetzen.
   - Während der Entwicklung LOD/HLOD, Shader-Kompilierung, Streamen von Zellen, CPU- und GPU-Zeiten getrennt prüfen. Vorläufige Messvorgabe für beide PCs: nativer 1080p-Export, High, VSync aus, kein erzwungener Zeitschritt, identische Sichtweite, Wetterfolge und Bevölkerungsdichte. Je drei Läufe pro Szene, einschließlich Kaltstart. LA je 960 m bei Tag und Nachtregen nach 3 s Einlauf. Zusätzlich Brooklyn, Kampf und Flucht unter Fahndung, jeweils mit Zellwechsel. Pro Abschnitt ≥60 FPS im Mittel, 1-%-Low ≥50 FPS; Bildzeiten über 100 ms mit Ort und Ursache erfassen. Wiederkehrende Aussetzer, sichtbare LOD-Sprünge und verlorene Eingaben verhindern die Abnahme. Lokale Bildrate, Kodierung und Browserlatenz gesondert ausweisen.
4. Assets und Generatoren durch die Gate-Prüfungen führen. Keine unbestätigte GPU-Leistung aus lavapipe- oder llvmpipe-Bildern ableiten.

## 2. Zusammenführung und spielbare Kopien

1. `git fetch origin` und `git merge --no-ff origin/agents/team-1`.
2. Fertige Themen jeweils mit `git merge --no-ff` in den Integrationszweig übernehmen. Keine Rebase-, Force-Push- oder Squash-Schritte.
3. Auf dem exakten Release-Kandidaten einen frischen Worktree erstellen und `RUN_ALL: PASS`, Export, Smoke, LFS, SHA-256-Manifeste und sauberen Baum nachweisen.
4. Eine lokale Release-Kopie und eine Pod-Kopie erzeugen. Beide erhalten Commit-ID, Build-ID, Renderer, GPU, Treiber, Einstellungen und Prüfsummen.
5. Die private 4090-Anbindung mit Forward+, Bild, Ton, Eingabe, Speichern, Wiederverbinden und längerer Session prüfen. Erst nach diesem Test geht der private Link an Bärbel.

## 3. Playtest und Rückmeldung

Bärbel spielt den vollständigen Verlauf vom Hauptmenü bis zum Epilog und nutzt optionale Aktivitäten in derselben Kampagne. Fehler und Kritik werden mit Reproduktion, Save-Stand, Build-ID und Priorität erfasst. Korrekturen erhalten erneut Gate-, Performance- und Exportnachweise. Der Release-Kandidat wird erst nach Bärbels ausdrücklicher Freigabe als Grundlage für Medien und Stores verwendet.

## 4. Trailer und Store

Trailer und Store-Uploads starten erst nach dem vollständigen Playtest und der ausdrücklichen Freigabe.

- Zwei filmische Trailer und ein Gameplay-Trailer werden mit originalem Spielmaterial produziert.
- Für druckvolle Musik eigene Kompositionen und Aufnahmen ohne fremde Samples oder Content-ID-Registrierung bevorzugen. Rechte an Komposition, Aufnahme, Synchronisierung und weltweiter kommerzieller Nutzung ohne laufende Gebühren dokumentieren. Projektdateien und Lizenznachweise archivieren. Plattformprüfungen vor Veröffentlichung durchführen und jede Meldung vor Freigabe klären. Auch bei eigener Musik lassen sich spätere irrtümliche Ansprüche Dritter nicht garantieren oder ausschließen.
- Steam, Epic Games Store und weitere Plattformen werden erst danach vorbereitet. Build, Signierung, Lizenzdatei, EULA/Datenschutz, Altersfreigabe, Screenshots, Trailer und Änderungsprotokoll müssen zusammenpassen.
- Hochladen, Veröffentlichen oder andere externe Einreichungen erfolgen nur nach ausdrücklicher Freigabe der Eigentümerin.
