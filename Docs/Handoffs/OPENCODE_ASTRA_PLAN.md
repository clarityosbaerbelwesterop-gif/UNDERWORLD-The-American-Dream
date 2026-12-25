# UNDERWORLD – Gesamtplan

Arbeitsstand 25.12.2026. Grundlage sind GAME_DESIGN §1–7, die Missionsentwürfe, PRODUCTION_PLAN P1–P10, TASK_BOARD, BLOCKERS, die Team- und Vorgängerjournale sowie die Git-Sichtung. Der frühere M01-Meilenstein deckt nur Station 3 ab.

**Aktuell seit 21.12., 13:56 MEZ: ausschließlich solo.** Die früheren Arbeitsverteilungen sind historisch. Der private Spieltest und die RTX-Messungen sind in [r62-demo.md](astra/r62-demo.md) dokumentiert. M07-Dialogkamera und gespeicherte Startposition wurden lokal gezielt geprüft; anschließend Traffic-Stopp und gestaffelter Aufbau geparkter Fahrzeuge. Frischer Gate-Lauf für `a319dff8` erreichte `test_story_ny_checkpoint`, dann Harness-Timeout bei 20 Minuten ohne Gesamtresultat. Der neueste Stream-Patch braucht einen eigenen frischen Gesamtlauf. SSH war zuletzt um 21:21 MEZ nicht erreichbar, Link HTTP 404; daher keine RTX-Messung. Kein neuer Pod und keine Aufladung beauftragt.

Seit 18:10 MEZ ab `01a2ad9e`: drei Arbeitsbäume mit `#max`. `r61-story` betreut M08–M16, `r61-perf` Leistung und Bedienung, `r61-world` optionale Aufträge, Fahrzeuge und PBR. Haupt-Astra koordiniert Eingabetests M01–M07, Spielstände, GPU, Sicherung und Integration. Nach Prüfung je Paket `git merge --no-ff` und Folgeauftrag an dieselbe Sitzung.

Änderung 18:40 MEZ: ausschließlich lokale Arbeit bis mindestens 21:40 MEZ und neuer Portmeldung von Bärbel. Keine SSH-Verbindung oder automatische Wiederholung zum Pod. Danach 1080p-Leistungsmessung, eigene prozedurale PBR-Materialien, privater Spieltest auf der 4090 und drei HUD-freie Bilder für itch.io und Ko-fi unter `Docs/Kickstarter/screenshots/`. Ergebnisse nach jedem Auftrag lokal sichern. Trailer und Veröffentlichung bleiben gesperrt.

## 1. Integration und Fehler mit hoher Priorität

- [x] T-SYNC-01 · Ausgang `55b5aaad`, Team `052a16f1` über `fbe3657c` übernommen. Beide Reverts bleiben bestehen. L9 `fa5c4a83`, L11 `8b7b6593`, L12 `412e8167`, L13 `969d2c65` beim ersten Abruf. L10 ohne eigenen Vorsprung. Keine Lane direkt übernehmen.
- [x] C13 · Ausgangsläufe scheiterten beim Gesamtexport. Kaltimport und Decal-Neubau korrigiert. Frischer Worktree `2abe46a6`: `RUN_ALL: PASS`, 2.718 Gameplay-Prüfungen, sauberer Baum. Für jeden Folge-Stand neu prüfen.
- [x] T-SYNC-02 · `dot-brooklyn-save-review` mit `04780bb6` über `dca3ef5f` integriert. Kampagnen- und Brooklyn-Arbeit enthalten. Der reguläre Durchlauf mit Schaden bleibt in Abschnitt 2 offen.
- [ ] C12 · `748f1b5d` integriert, 562 Gebäude, 16 Zellen und 299.600 Strahlenpaare in LA geprüft, keine durchlässigen oder unsichtbaren Hindernisse. Optische Abnahme, Platanenmaterialien und alte Prop-Bakes gesondert prüfen.
- [ ] T-PERF-02/03 · RTX 4090 / Forward+ / Vulkan / Xvfb: Linux-Build `2abe46a6` in 1080p bei 8,4 FPS. `cc83c928` High 8,1 FPS automatisch, 12,0 mit acht Arbeitsthreads. Ton und Physik schlafender Autos entlastet; Leistungsziel offen. Gleiche Streckenlängen nachweisen, Ausgabezeit und Simulation trennen, Zeichenaufrufe und Bildabweichungen prüfen. Weitere Fahr-, Kampf- und Verfolgungsstrecken offen.
- [ ] **T-PERF-05 · PC auf PS5-Niveau.** Beim Bau und bei der Politur auf beiden Hardwareklassen messen. Vorgeschlagener Vergleichs-PC: Ryzen 7 3700X, Radeon RX 6700 10 GB, 16 GB RAM, SSD. Arbeitsziel pro Strecke: 1920×1080, High, mindestens 60 fps im Mittel (16,67 ms), 1-%-Low ≥ 50 fps, keine wiederkehrenden Bildzeiten über 100 ms. Hardware und Schwellen sind Arbeitsannahmen. Die Abnahme erfordert Messungen auf dem realen Vergleichs-PC. Siehe [Release-Reihenfolge](../RELEASE_SEQUENCE.md).
- [ ] T-OW-12 · `1b0767d1` frisch 2.793 Prüfungen grün. `cc83c928`: Nach dem Ortswechsel in Brooklyn schwankt die sichtbare Verkehrsdichte. Anfahrende Spuren prüfen, Abstand, Personen- und Autobudget einhalten, Gesamtprüfung wiederholen.
- [ ] C13 · `a66537aa` Bildbelege und `04c7a5f6` Exportdiagnose mit aktuellem CI-Job vergleichen. `87630c5c` steckt in C12. `92eaa0a5` und `6745662e` wegen geschütztem run_all.sh zurückstellen. Exporttests außerhalb des geschützten Skripts nutzen.
- [ ] T-SAVE-03 · C10/C9 · `7065efea`: drei Profile, Story und Erkundung gemeinsam, Dead Drop mit isoliertem Autosave. Kein getrennter Freispielmodus. Erstes Laden nach Wings und nach Prozessende, vollständige Welt- und Missionszustände, Ausfall beim Schreiben und Rückkehr aus Checkpoints weiter prüfen.

## 2. P8 · Story und Spielverlauf (C7, C8)

Jede Zeile braucht freigegebenes Design, Szenen und Dialoge, Spielkamera und Übergaben, Fehlschlag und Wiederholung, Speichern und Neustart, Eingabe-Durchlauf mit regulärem Schaden und beschriftete Aufnahmen. Direkt gesetzte Testzustände separat zählen. Am Ende einen verbundenen Durchlauf vom Hauptmenü bis zum Epilog archivieren.

| Station | Prüfung und Ausbau |
|---|---|
| 1 M00 Arrival | Hangar, Sam, Wagen, Fahrt zur Bleibe, erster Weltstand |
| 2 M02 The Route | Abholung, Übergabe, nördliche Route, Heimweg, Paket nach Unfall |
| 3 M01 Dead Drop | Telefon, Marco, Garage und Hinterhalt, Dachschütze, Paket und Verfolgung, Auszahlung genau einmal, beide Checkpoints |
| 4 M04 The Raid | Lagerhaus, Verwundung, Whitlock, erster Kampf bis Fluchtauto ohne Inszenieren eines Startzustands, Fahndung abschütteln |
| 5 M05 Wings | Flugplatz, Einstieg, Unfall, Neustart und Flug, Übergabe ohne verlorenen Spielstand |
| 6 M06 New York | Übergabe, Zimmer, Fenster, Taxigarage und erste Schicht |
| 7 M07 Brooklyn | Kontakte, Lager, Wachen, Verkauf und Folgen |
| 8 M08 Production | Kings, Warenfluss, 80/20 reproduzierbar abrechnen |
| 9 M09 The Bank Job | Crew, Bank innen statt bisheriger Außenlösung, Verluste, Kamera, Fahndung |
| 10 M10 The Farm | Versteck, eigenes Farmgelände, Überfall, Brand, Flucht |
| 11 M11 Revenge | Rivalen, Kartell, Lieferung und Rückfahrt |
| 12 M12 Taken | Entführung, Angebot, Absage und Ausbruch |
| 13 M13 Gold Depot | Beide Fraktionen, Depot, Gold und Flucht |
| 14 M14 Revelation | Belege für Sams Verrat, Begegnung und Inszenierung |
| 15 M15 Finale | Beide Bosse, Sam, Kamerafreigabe bei Tod und Neustart |
| 16 M16 Four Years Later | Familie, Zeitsprung, Abschluss, Abspann und erneutes Laden |

## 3. Systeme, Welt, Produktion und Abnahme

- [ ] P1/P2 · Katalog und Kampfdaten auf Vollständigkeit gegen beide Kapitel prüfen. Katalogbau, UVs, Texeldichte, Bakes, LOD/HLOD, Impostor, Kollision, Terrain/Erosion und Streaming messen. Generatoren samt Negativkontrollen im Gate.
- [ ] P7 · C2/C4 · Alle zehn Waffen an der Hand, Griff und Mündung, Wechsel, Rad, Inventar, Funde, Munition, Wurf, Nahkampf, Deckung, Vault, Rüstung, Trefferzonen, Gesundheit, Ragdoll und Boss-Phasen. Spieler und KI zusammen prüfen. L10 bis Übergabe koordinieren.
- [ ] P7 · C5/C6 · Limousine, Pickup, Van, Streife, Muscle-Car, Taxi, Motorrad und Flugzeug mit eigener Physik, Schaden, Ein-/Ausstieg. Ampeln, Stau, Verkehr, Fahrzeugdiebstahl, Fußgängerroutinen, Polizei, Suche, Krankenhaus und Festnahme. B-009 wiederholen.
- [ ] P7 · C6/C8/C10/C12 · Fortschritt, Handel, Territorien, Jobs, Taxi, Tageszeit und Wetter speichern und testen. Kein mehrfaches Einkommen nach Wiederholung. Handy, Minimap und GPS mit Missionszielen verbinden.
- [ ] P3/P8 · C12 · LA mit East Hollow, Crestmont, Downtown, Seaview, Flughafen, San Ardo, Freeways, Hafen und ländlichem Norden. Calloway, Hangar, Lagerhaus und Innenräume ausarbeiten. L9-Audit, Fassaden, Ampeln, Wege, Dichte, Schilder, Vegetation und Abnutzung prüfen.
- [ ] P3/P8 · C8/C12 · Brooklyn ausarbeiten, Manhattan, Queens, Bronx, Staten Island, Park, U-Bahn und Brücken bauen. Kalter Look, nasse Straßen, Dampf. Für beide Städte Streaming, LOD, Tageszeiten, belebte Straßen und Grenzübergänge prüfen.
- [ ] P4 · Jason nach Konzept, eigenes Gesicht, Bart, Haare, Kleidung und Rig. Marco, Sam, Whitlock, Kartelle samt Bossen, Kings, Polizei, FBI und mindestens 40 Zivilvarianten. Vergleichstafeln, Clipping, Animationen, Spielkamera. L12/L13 und L4-Übergabe beachten.
- [ ] P5 · Alle Waffen, Fahrzeugkarosserien, Innenräume, Türen, Glas, Licht, Räder, Sockets, beschädigte Varianten und tragbare Requisiten bis zur unabhängigen Abnahme. Alle PT-Platzhalter aus dem Spiel und Export entfernen.
- [ ] P6 · C3/C11 · L11/L13-Übergabe. Start/Stopp, Drehung, Deckung, Kampf, Fahrzeug, Tragen, Gesicht und Lippen, IK und Fußkontakt ≤ 1 cm. FX pro Waffe und Material, Feuer, Splitter, Regen, Dampf, Reifen. Synthese, Foley, Musik, Radio, Ambience, Mix, Hörprüfung.
- [ ] P9 · C9 · Hauptmenü als Einstieg, Pause, Laden, Optionen, Bedienung mit Maus/Tastatur und Pad, Barrierefreiheit, Untertitel, DE/EN und HUD auf mehreren Auflösungen. B-010 bei Deckung, Fahrzeug und Dialog wiederholen.
- [ ] P9/P10 · C12/C13 · Vorher/Nachher-Bilder und Fehlerliste, Regressionen, Langzeitbetrieb, CI, Linux-Export mit Spielstart und Ressourcenprüfung, Windows nach Plattformwahl. Lizenzen und Release-Checkliste einschließlich Signierung. Keine Veröffentlichung ohne Freigabe.

## 4. Verbindlich vor der letzten Politur · Briefing vom 19.12.2026, 19:25 MEZ

Alle Angebote sind freiwillig und liegen auf den Straßen der laufenden Kampagne. Erkundung, Story, Taxi, Nebenaufträge und Belohnungen teilen sich ein Profil. Kein weiterer Modus im Menü. Die Story muss bis zum Abspann auch ohne Nebenaufträge funktionieren. Die konkreten Reihen, Orte, Texte und Beträge bleiben Entwürfe für die Abnahme.

- [ ] **T-OW-13 · Fortschritt.** Aufträge über `SideJobs` mit dem bestehenden HUD/GPS verbinden. Den Abschluss zusammen mit Geld, Besitz und Freischaltungen speichern. Nach Tod, Festnahme, Wiederholung, Schreibfehler, Prozessende, Stadt- und Profilwechsel auf doppelte Belohnungen und verlorene Fortschritte prüfen. Alte Spielstände erhalten.
- [ ] **T-OW-14 · Banken.** Mehrere erreichbare Filialen mit eigener Beute und eigenen Sperrzeiten. Den Überfall bewusst starten, Alarm und echte Polizeiverfolgung auslösen, Beute aufnehmen und aus dem Suchgebiet entkommen. Verlust bei Tod/Festnahme. Getrennte Orte und Fortschritte von M09. Wege zu Fuß und per Auto, verschiedene Fluchtrouten, Innenräume und Kameras prüfen.
- [ ] **T-OW-15 · Weed-Dealer und Gang-Operationen.** Mehrteilige Nebenreihe: Kontakt, Vertrauensprobe, Entscheidung mit Folgen. Danach fremde Labore übernehmen, Besitz verteidigen, Warenbestand aufbauen, Abnehmer wählen, Ware ausliefern und abrechnen. Standort, Besitz, begrenzte Bestände und Erlös müssen zusammenpassen. Hauptmissionen M07/M08 bleiben eigenständig.
- [ ] **T-OW-16 · Spontane Ereignisse.** Wechselnde Begegnungen nach Gebiet und Tageszeit, etwa Panne oder dringender Kurierdienst. Vorbeifahren bleibt möglich. Keine Übernahme von Eingabe, Ziel oder Kamera während anderer Aufträge. Abstand, Wiederholungspause, Entladen und Aufräumen prüfen.
- [ ] **T-OW-17 · Seltene Autos.** Weitere mehrteilige Reihe mit Bergung, Reparatur und Bewährungsfahrt als Entwurf. Freischaltbare Garage, auffindbare Einzelstücke mit eigenem Fahrverhalten, Silhouette, Material und Belohnungswert. Fahren, Schaden, Bergung, Wiederfinden und Schutz vor Doppelspawn prüfen.
- [ ] **T-MIS-06 · Spieltiefe beider Nebenreihen.** Mehrere eigenständige Missionen je Reihe, unterschiedliche Ziele, wiederkehrende Kontakte, Dialoge, Entscheidungen und sichtbare Folgen. Jede Reihe soll eine dauerhaft nutzbare Spielmöglichkeit eröffnen. Mit regulärem Schaden, Eingaben, Neustart und Rückkehr in die Hauptgeschichte in einem Profil nachweisen. A stimmt die Erzählung ab, B die Fahrzeugbasis, C die Anschlüsse an Welt und HUD. Astra integriert und prüft. Nach ihrer getesteten Übergabe stoppen die drei Agenten.

## 5. Export und privater Spielzugang nach der Politur

- [ ] **T-BUILD-04 · Spielbarer Direktlink für Bärbel.** Beim Linux-Export den GPU-Stream mitplanen: Godot Forward+ auf der RTX 4090, Bild- und Tonübertragung in den Browser, Mausfang, Tastatur und Pad, Vollbild, Pause, Wiederverbinden und Speichern. Vorab am bestehenden Pod prüfen, ob Hardware-Encoder, Audio, privater HTTPS-Zugang und Rückkanal verfügbar sind. Nur das Spiel zugänglich machen. Keine öffentlichen Administrationsdienste, keine Zugangsdaten im Repository. Bei Unterbrechung Profil sichern und lokal wiederherstellen können.
- [ ] Nach der Politur den **genauen Export** extern im Browser testen, einschließlich Neuladen, Verzögerung und einer längeren Eingabesitzung. Erst nach erfolgreichem Verbindungstest den privaten Direktlink mit Gültigkeit und Laufzeit übergeben. Voraussetzung: ein bestätigtes, ausreichend langes GPU-Zeitfenster. Keine automatische Aufladung, neuen Dienste oder Datenträger buchen. Die Sicherung vor 02:15 MEZ am 20.12. bleibt verbindlich.

## 6. Release-Reihenfolge nach Bärbels Briefing vom 19.12.2026, 19:56 MEZ

Diese Reihenfolge ist bindend. Trailer und Store-Arbeiten beginnen erst nach Bärbels vollständigem Durchspielen und ihrer ausdrücklichen Freigabe.

1. **Fertigbau:** alle Hauptmissionen bis M16, Banken, Dealer-/Gang-Reihen, Zufallsereignisse, Sonderfahrzeuge, Speichern, UI, Audio, Animation, Welt und Lokalisierung zusammenführen. Keine separate Free-Roam-Welt.
2. **Polish:** Look, Materialien, VFX, Audio-Mix, Kameras, Eingaben, Kollision, Missionseinstiege und Wiederholungen in beiden Städten prüfen. Sichtbare PT-Platzhalter vor der Abnahme ersetzen.
3. **Performance:** auf RTX 4090 und dem T-PERF-05-Zielprofil messen. LOD/HLOD, Sichtweite, Streaming, Shader, Schatten, Reflexionen, Vegetation, NPCs und Fahrzeuge nach Framezeit optimieren. Jede Änderung mit Bildvergleich und Gameplay-Regression prüfen.
4. **Zusammenführen:** getestete Agentenstände mit `git merge --no-ff` in den Astra-Integrationszweig übernehmen. Danach frischer Gesamtgate-Lauf vom exakten Merge-Commit, sauberer Arbeitsbaum, Export, Smoke, Prüfsummen und ein Bericht mit den beiden Performanceprofilen.
5. **Spielbare Kopien:** Linux-Release und weitere vereinbarte Plattformkopien erstellen, Start, Save/Load, Input und Ressourcen prüfen. Die 4090-Ausgabe mit privatem Browser-Rückkanal vorbereiten; der Link gilt erst nach externem Verbindungstest als geliefert.
6. **Bärbels Playtest:** privaten Link und geprüfte Kopien übergeben. Bärbel spielt die Kampagne vom Hauptmenü bis zum Abspann mit Nebeninhalten, gibt Kritik und meldet Blocker. Feedback wird als Fehlerliste erfasst, behoben, erneut getestet und in einem zweiten Merge dokumentiert.
7. **Freigabe:** erst nach Bärbels Durchspielen, der Einarbeitung ihrer Kritik und ihrer ausdrücklichen Freigabe beginnt die Trailer- und Store-Phase. Zwei filmische Original-Trailer und ein Gameplay-Trailer. Musikrechte und Plattformprüfungen gemäß [Release-Reihenfolge](../RELEASE_SEQUENCE.md) belegen.
8. **Store:** Steam, Epic Games Store und weitere Plattformen erst nach separater Eigentümerfreigabe, Plattformwahl, Kontozugriff, Altersfreigabe, Datenschutz/EULA, Build-Signierung, Lizenzprüfung und finalem QA hochladen. Keine Veröffentlichung oder externe Einreichung ohne Bärbels explizite Zustimmung.

## 7. Nachweis und Entscheidungen

Für jeden Schritt frischer Commit, RUN_ALL: PASS, vergleichbare Check-Zahl, echte Debug-Gegenproben, saubere Generierung, Handoff und Bericht. Für Kunst zusätzlich Referenzen und Maße, eigene prozedurale PBR-Texturen, acht Phasen laut QUALITY_GATE, unabhängige Wertung ≥ 4 in jeder zutreffenden Kategorie, technischer Export und Godot-Bild unter Spiellicht. Softwarebilder immer mit Renderer und lavapipe bzw. llvmpipe beschriften. Keine FPS daraus ableiten.

Offen bei Bärbel bleiben B-004, Schicksale und Namen aus den Entwürfen, Währung, B-008, Gegnertuning, Mocap E-3, Stimmen E-6, Altersziel E-8, Look, Plattformen und vorgeschlagene TDs. Kosten und Veröffentlichungen bleiben gesperrt. GPU-Messungen und Spieltests begleiten die Entwicklung. Vor der letzten Politur müssen die Abschnitte 2–4 zusammen funktionieren.
