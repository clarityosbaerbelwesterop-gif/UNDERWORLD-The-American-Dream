# T-SAVE-02 · Kampagne · in Arbeit

Prüfstand `3a4adbdf` auf `agents/claude-code-campaign` ab `62c9d35b`. [Bericht und Testergebnisse](../../Reports/BERICHT_T-SAVE-02.md). Keine Übergabe zur Integration.

- `63704f5b` trennt den Einstieg aus L.A. über `campaign_m01` vom direkten Start über `autosave`. GameBoot bindet Ziel und Mission an die aktuelle Instanz. Der nächste Start erbt das Rücksprungziel nicht. Die Auszahlung ist an den ersten Eintrag der Mission in der Storyliste gebunden.
- `d9fe67a5` setzt die räumliche Tonberechnung für Fahrzeuge aus, solange sie keinen Platz im Szenenbaum haben.
- `bd6c2e44` hebt beim Ausstieg die Fußposition nur innerhalb der Stufenhöhe auf eine begehbare Oberfläche an. Die Freiraumprüfung bleibt aktiv.
- `3a4adbdf` leitet die Entfernungskontrolle für das Paket nach dem Laden eines Checkpoints aus dem wiederhergestellten Zustand ab.

## Wiederholung

Godot 4.7.2, importiertes Projekt, getrennte temporäre Speicherordner. Die Negativkontrollen müssen fehlschlagen. Aus dem Repo-Stamm ausführen.

```bash
run_uw_test() {
    UW_SAVE_DIR="$(mktemp -d)" godot --headless --path GodotProject --fixed-fps 60 --script "res://Tests/$1.gd"
}
for test in test_save test_boot test_settings test_audio test_vehicle test_mission test_story_world
do
    run_uw_test "$test" || exit 1
done
UW_CAMPAIGN_SABOTAGE=mixed run_uw_test test_save
UW_AUDIO_SABOTAGE=detached run_uw_test test_audio
UW_CAMPAIGN_SABOTAGE=stray run_uw_test test_story_world
UW_CAMPAIGN_SABOTAGE=depleted run_uw_test test_mission
```

Der Eingabetest verwendet einen separaten Speicherordner und `UW_RNG_SEED=2`. Die normale Story-Suite und der standardmäßig unverwundbare M01-Test sind kein Ersatz für diesen Lauf.

## Abgrenzung

L9 `55af9a9d` ist kein Vorfahr von team-1 `16c07c48`. Der Vergleich ab gemeinsamer Basis zeigt noch 25 Dateien mit NY im Pfad. Vor C8 die Übernahme anhand der Historie und des Regie-Journals nachweisen. Der mitgelieferte Brooklyn-Patch wurde nur in einer separaten Testkopie erprobt. Bei späterer Übernahme die einmalige Startoption aus SaveGame wiederverwenden, die Speicherplatztrennung in GameBoot behalten und bei neuem Spiel auch `GameBoot.CAMPAIGN_SLOT` löschen. Bestehende Brooklyn-Dateien nicht ersetzen.

Offen bleiben die Punkte aus [L9-Kollision](../REQ_ASTRA_L9_COLLISION_EXPORT.md) und [L9-Materialien](../REQ_ASTRA_L9_MATERIAL_EXPORT.md). Keine Änderung am Teamstand oder an PR #67.
