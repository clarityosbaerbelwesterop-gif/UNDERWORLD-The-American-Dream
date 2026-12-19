# T-MIS-05 · Brooklyn nach Prozessende · 19.12.2026 17:47 MEZ

**Teilprüfung ab `0757aec8`.** Zwei getrennte Durchläufe, jeweils Godot 4.7.2 headless mit 60 festen Schritten/s, CPU 0–1, pro Durchlauf ein leeres `UW_SAVE_DIR` für beide Prozesse. Regulärer Schaden. Keine Positionsänderungen durch den Test in Brooklyn.

1. `res://Tests/test_la_wings_resume.gd` bis Prozessende laufen lassen. Beide Male Exit 0. Ausgangslage: Profil 2 nach Raid, Wings per Eingabe abgeschlossen. Gespeicherte LA-Flugposition `(701.5253, 225.0687, 336)`, NY ohne Flugkoordinaten.
2. Neues Godot mit demselben Speicherordner: Hauptmenü → Enter → Pfeil ab → Enter. Beide Male `campaign2_world_ny`, 4.500 Dollar, M00/M02/M01/M04/M05 auf Platte und im Spiel. Jason steht bei `(-77, 0.160182, 18)`, zu Fuß, steuerbar, verwundbar. M06 ist die nächste Mission.
3. Ab Bodenkontakt und aktivem Marker: `move_forward` bis zum Missionsstart, höchstens 180 Physikschritte. Stillstand bei `(-75.14717, 0.160943, 16.18984)`. Zweiter Anlauf: vorher `move_left` bis X < -78.15, höchstens 120 Schritte, dann wieder vorwärts. Ende `(-75.05959, 0.160943, 16.15752)`. Beide Male außerhalb des 2,4-m-Startkreises um `(-77, 0.16, 12)`. Die Gegenprobe `UW_STORY_SABOTAGE=1` im zweiten Prozess scheitert am selben Punkt und liefert daher keinen zusätzlichen Nachweis.

**Automatisiert:** `res://Tests/test_ny_m06_restart.gd` startet nacheinander den Wings-Test und `res://Tests/tools/ny_m06_continue.gd`. Zweimal PASS (beide Prozesse Exit 0), einschließlich sichtbarem M06-Marker bei `(-77, 0.16, 12)`. Gegenprobe `UW_SLOTS_SABOTAGE=city` nur beim Fortsetzen: Exit 1, ein Fehler beim Laden von Brooklyn. Die Prüfung endet vor dem ersten Schritt.

**Manueller Kollisionsnachweis `db73bee8`:** `res://Tests/tools/ny_m06_corridor.gd` liefert Exit 1. Der Spielerzylinder (Radius 0,35 m, Höhe 1,80 m; Abfrage 5 cm angehoben, World-Maske 1) hat am Spawn null Treffer. Auf X = −77 blockieren die Geländer `UCX_SM_NY_SubwayEntrance_00` bei Z = 15,95–16,80 und `_01` bei 18,50–19,35 (5-cm-Raster). Schritt 27 trifft `_00`, Schritt 31 die Telefonzelle `UCX_SM_LA_PhoneBooth` neben der Laufspur. `GodotProject/Scenes/World/NY/Cell_1_2.tscn:1844,1833`, unter `Props/@Node3D@2410` und `@Node3D@2409`.

**Generator:** Für die Spielerachse X = −77 ± 0,50 m, Z = 12–21 m einschließlich Körperradius X = −77,85…−76,15 und Z = 11,65…21,35 freihalten. Die durchgehende Box (1,70 × 1,80 × 9,70 m) trifft genau die zwei Geländer. Gedrehte Geometrie berücksichtigen.

## Manueller Lauf ab `2766e6d6`

`ny_m06_walk.gd` verwendet eine frische Kopie beider Profil-2-Dateien nach Wings. Nur Eingaben, normaler Verkehr und Schaden. Über die offene Westseite des Geländers (X/Z `−80,65/19` → `−80,65/12`) startet M06. Der Zimmerbereich löst die Vermieterkamera aus, die Eingabe wird gesperrt und kehrt mit dem Garagenziel zurück. Über `−84/14` → `−84/168` → `76/168` erreicht Jason die Taxigarage. **Exit 0, 8 Prüfungen:** alle drei Ziele in Reihenfolge, 100 HP, sechs Missionskennungen im Spiel und auf Platte. Geld durchgehend 4.500 Dollar. Keine Abbuchung beim Vermieter beobachtet; `CH2_World_NY.json:60–101` nennt keinen Mietbetrag. Keine Taxischicht geprüft.

Aufruf mit eigenem `UW_SAVE_DIR` nach `test_ny_m06_restart.gd`: `taskset -c 0,1 "$GODOT" --headless --fixed-fps 60 --path GodotProject --script res://Tests/tools/ny_m06_walk.gd`. Für jeden Lauf eine unbespielte Kopie nehmen, da der Abschluss speichert. `-- --straight` anhängen für den direkten Weg nach der Generatoränderung. Vor der Änderung: Exit 1 bei `(-76.031, 0.161, 16.445)` am Geländer `_00`. Gegenprobe `UW_STORY_SABOTAGE=1` mit Umweg: Exit 1 am Marker, M06 startet nicht. Beide Laufvarianten bleiben außerhalb des Gates.
