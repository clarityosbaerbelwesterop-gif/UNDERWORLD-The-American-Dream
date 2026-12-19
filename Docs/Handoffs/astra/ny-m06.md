# T-MIS-05 · Brooklyn nach Prozessende · 19.12.2026 16:38 MEZ

**Teilprüfung ab `0757aec8`.** Zwei getrennte Durchläufe, jeweils Godot 4.7.2 headless mit 60 festen Schritten/s, CPU 0–1, pro Durchlauf ein leeres `UW_SAVE_DIR` für beide Prozesse. Regulärer Schaden. Keine Positionsänderungen durch den Test in Brooklyn.

1. `res://Tests/test_la_wings_resume.gd` bis Prozessende laufen lassen. Beide Male Exit 0. Ausgangslage: Profil 2 nach Raid, Wings per Eingabe abgeschlossen. Gespeicherte LA-Flugposition `(701.5253, 225.0687, 336)`, NY ohne Flugkoordinaten.
2. Neues Godot mit demselben Speicherordner: Hauptmenü → Enter → Pfeil ab → Enter. Beide Male `campaign2_world_ny`, 4.500 Dollar, M00/M02/M01/M04/M05 auf Platte und im Spiel. Jason steht bei `(-77, 0.160182, 18)`, zu Fuß, steuerbar, verwundbar. M06 ist die nächste Mission.
3. Ab Bodenkontakt und aktivem Marker: `move_forward` bis zum Missionsstart, höchstens 180 Physikschritte. Stillstand bei `(-75.14717, 0.160943, 16.18984)`. Zweiter Anlauf: vorher `move_left` bis X < -78.15, höchstens 120 Schritte, dann wieder vorwärts. Ende `(-75.05959, 0.160943, 16.15752)`. Beide Male außerhalb des 2,4-m-Startkreises um `(-77, 0.16, 12)`. Die Gegenprobe `UW_STORY_SABOTAGE=1` im zweiten Prozess scheitert am selben Punkt und liefert daher keinen zusätzlichen Nachweis.

**Hindernisse prüfen:** `GodotProject/Scenes/World/NY/Cell_1_2.tscn:1844` platziert den U-Bahn-Eingang direkt am Spawn `(-77, 0.16, 17.643276)`; Zeile 1833 die Telefonzelle bei `(-75.6, 0.16, 16.394392)`. Beide haben Kollisionsgeometrie. Kein eindeutiger Kollidernachweis. Der Testfahrer erreicht den Marker auf diesen zwei Wegen nicht. Andere Wege bleiben offen.

Kein Nachweis für Vermieter, Mietzahlung oder Taxigarage. `CH2_World_NY.json:60–101` definiert ein Gebiet, eine Kamerasequenz und die Garage; kein Mietbetrag angegeben. Nach zwei Versuchen gestoppt, keine fehlgeschlagene Suite ins Gate aufgenommen.
