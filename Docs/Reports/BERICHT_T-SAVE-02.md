# Kampagne und Spielstände · T-SAVE-02

**In Arbeit.** Basis `agents/claude-code` bei `62c9d35b`, separater Prüfstand `agents/claude-code-campaign` bei `3a4adbdf`. Linux, Godot 4.7.2.stable.official.ed1daf0bf, headless, 60 feste Schritte pro Sekunde. Keine Grafikabnahme und keine Freigabe zur Integration.

## Spielverlauf

Der Eingabetest beginnt in LA_World mit leerem Profil. Ein Skript liest Positionen, Missionsziel und Fahrzeugzustand und drückt die im Spiel belegten Aktionen. Die Wegpunkte wurden im Lauf angepasst. Es gibt keine Unverwundbarkeit, Teleports, direkten Missionsabschlüsse oder Änderungen am Inhalt der Spielstände. Der Einstieg über das Hauptmenü gehört nicht zu diesem Test.

- **Arrival**. Jason erreichte den Marker, sprach mit Sam, stieg in Sams Wagen und fuhr zum Safehouse. Wechsel zu M02 nach 7.141 Physikschritten. Der echte Spielstand enthält 500 Dollar und nur M00 in der Storyliste.
- **The Route**. Der Test setzte mit einer unveränderten Kopie dieses Spielstands in einem neuen Prozess fort. Nach der Abholung und einem Totalschaden erfolgte der Rücksprung zum Marker. Vor der Korrektur wertete das Spiel die noch ausstehende Abholung als zurückgelassenes Paket. Nach der Korrektur führten drei Totalschäden zu drei erneuten Abholungen. Im Protokoll stehen die Paare Ausfall → Abholung bei 8043 → 13322, 14187 → 18222 und 22122 → 23962.
- Die Eingabetests liefen auf dem ursprünglichen L.A. Die 16 Zellenszenen enthalten laut Layoutprüfer keine platzierten Gebäude. Der L.A.-Kandidat und seine Kollisionen brauchen eine eigene Abnahme. Eine befahrbare Strecke auf diesem Stand belegt die Befahrbarkeit des neuen L.A. nicht.

## Verbundener Lauf ab dem Arrival-Spielstand

Nach einem Totalschaden in The Route holte Jason das Paket erneut ab, lieferte es in Downtown aus und erreichte Crestmont und das Safehouse. Die Checkpoints 1 und 5 wurden ausgelöst. Der L.A.-Spielstand enthielt 2.000 Dollar und M00/M02.

Der echte Marker startete Dead Drop. Der Eingabehelfer aus Tests/tools/m01_autopilot.gd spielte mit normalem Schaden. Nach elf Toden und Neustarts endete die Mission erfolgreich. Die gespeicherten Checkpoints 2 und 5 wurden als Dateien mit gültiger SHA-256-Prüfsumme gesichert. Nach der Auszahlung von 2.500 Dollar enthielt der L.A.-Spielstand 4.500 Dollar und M00/M02/M01. The Raid startete am Marker. Der Eingabehelfer scheiterte am ersten Kampf. Kein Engine-Fehler im Protokoll. Ein zweiter Lauf kam in Dead Drop innerhalb von 900 Spielsekunden nicht über den Hinterhalt hinaus. Kein durchgehender Nachweis bis zum Abspann.

Der frische Import und der Pipeline-Smoke-Test für 3a4adbdf bestanden. Die Gesamtprüfung wurde bei Schritt 7 ohne Endergebnis unterbrochen. Der GitHub-Lauf 49693730198 für den Teamstand ist rot. Kein Merge.

## Technische Tests

Jeder Test lief in einem isolierten Speicherverzeichnis. Die Zahlen beziehen sich auf die einzelnen Skripte und sind kein Gesamtergebnis.

| Godot-Test | Erfolgreiche Prüfungen | Gegenprobe |
|---|---:|---|
| test_save | 68 | UW_CAMPAIGN_SABOTAGE=mixed vermischt die beiden Speicherplätze und löst drei Fehler aus |
| test_audio | 42 | UW_AUDIO_SABOTAGE=detached löst einen Prüffehler und einen Engine-Fehler aus |
| test_boot | 7 | Start und HUD |
| test_settings | 56 | Einstellungen und Tastenbelegung |
| test_vehicle | 132 | Vor dem Fix drei Fehler bei 33 cm. 40 cm und eine versperrte Tür bleiben gesperrt |
| test_story_world | 35 | UW_CAMPAIGN_SABOTAGE=stray reproduzierte in der ersten Testfassung die Fehlerschleife nach der Paketaufnahme |

Die Story-Suite setzt Positionen, erzwingt im Wiederholungstest einen Fehlschlag, schützt die Figur im Kapiteltest und simuliert die Rückkehr aus Dead Drop. Für den regulären Spielfortschritt zählt nur der Eingabetest. Die Wiederholung hat eine eigene Testwelt, damit der Verkehr im bisherigen Kapiteltest unverändert bleibt.

## Drei getrennt geprüfte Anhänge

**Brooklyn.** Der unveränderte Patch auf der Basis bestand 59 Speicherprüfungen. Fortsetzen und neues Spiel wurden jeweils ohne Brooklyn-Datei, mit gültiger Datei und mit beschädigter Datei geprüft. Alle sechs Prozesse endeten mit Code 0, aber jeweils 94 Engine-Fehlern durch Positionsabfragen an bereits aus der Szene entfernten Fahrzeugen. Mit Audiokorrektur und getrenntem Kampagnenplatz in einer lokalen Testkopie bestanden 68 Speicherprüfungen und alle sechs Wechsel ohne diese Fehler. Der Test löst den Abschluss von Wings direkt aus. Beim ersten Anlegen werden Geld und Story übertragen, bestehende Dateien bleiben bytegleich. Die Testkopie löscht bei einem neuen L.A.-Start auch den Kampagnen-Checkpoint. Keine C8-Integration. Der ursprüngliche Patch überschneidet sich inzwischen mit GameBoot und SaveGame.

**Materialien.** 17 von 17 Materialien bestanden mit den Testtexturen und in einem zweiten Lauf mit den lokal vorhandenen Originaltexturen. Gezielte Fehler bei UV, Normalen und ORM wurden jeweils mit Exit 1 erkannt. Kein Einbau in den L9-Generator.

**L.A. und Fußgänger.** 29 Manifest-Einträge geprüft. 16 Zellen, 562 Gebäude in Szenen und JSON, 93 Parkpunkte, keine Paare unter 6 m. test_world und test_street_life bestanden. test_world_collision meldet 2.631 Strahlen durch sichtbare Flächen und 12.846 Treffer an unsichtbaren Hindernissen, jeweils bei Referenzwert 0. Das sind Strahlen, keine Objektzahlen. Drei Prüfungen schlugen fehl. test_decals meldet vier schwebende Decals. Die älteren M01-Aufnahmen belegen weder diese Stadtversion noch Brooklyn.

## Nachtrag zu e2bd61a7 · Wiederholung nach einem Tod

Gegner waren nach einem Fehlschlag wieder da, verbrauchte Schüsse fehlten aber dauerhaft. Der gezielte Test in test_mission merkt sich vor dem Garagen-Checkpoint 7 Schuss im Magazin und 23 in Reserve, verbraucht alle und löst den Tod aus. Vor der Korrektur blieben 0 und 0. Jetzt kommen genau 7 und 23 zurück. Mit `UW_CAMPAIGN_SABOTAGE=depleted` bleiben erneut 0 und 0 und die Prüfung schlägt fehl. test_mission bestand mit 126 Prüfungen, test_save mit 68. Die Wiederherstellung gilt für den laufenden Prozess. Das Speicherformat auf der Festplatte wurde nicht erweitert.

Beim Wiedereinstieg mit dem unveränderten L.A.-Spielstand nach Dead Drop standen im Kampf von The Raid bei Schritt 3.600 noch 1 und 36 Schuss zur Verfügung. Nach dem Tod bei Schritt 3.614 waren es bei Schritt 3.690 wieder 12 und 60. Das bestätigt die Rücksetzung, nicht den Abschluss der Mission.

## Wiederverwendbare QA-Spielstände

[Nach Arrival](T-SAVE-02/after-arrival) · [nach The Route](T-SAVE-02/after-route) · [Dead Drop CP 2](T-SAVE-02/dead-drop-2) · [Dead Drop CP 5](T-SAVE-02/dead-drop-5) · [vor The Raid](T-SAVE-02/after-dead-drop)

Die fünf Ordner enthalten unveränderte Dateien aus dem Eingabelauf. Zu jedem Dead-Drop-Checkpoint gehört der L.A.-Stand vor Missionsbeginn. Alle sieben Prüfsummen wurden verifiziert. Zum Nachspielen nur mit einer Kopie arbeiten. Beispiel ab Repo-Stamm nach dem Import mit Godot 4.7.2.

```bash
export UW_SAVE_DIR="$(mktemp -d)"
cp Docs/Reports/T-SAVE-02/after-dead-drop/*.json "$UW_SAVE_DIR/"
UW_RNG_SEED=2 godot --path GodotProject res://Scenes/World/LA_World.tscn
```

Für die Level-Checkpoints den jeweiligen Ordner kopieren und den Missionsmarker in L.A. nutzen. Der direkte Levelstart liest den separaten Einzelspielstand.

Beide Ordner wurden mit e2bd61a7 in getrennten Godot-Prozessen aus L.A. über den echten Marker geladen. Jeweils `resumed=true`, Slot `campaign_m01`, Exit 0 und keine Engine-Fehler. Auf Checkpoint 2 folgte Zielindex 3, auf Checkpoint 5 Zielindex 6.
