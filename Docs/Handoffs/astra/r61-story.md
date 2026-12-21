# T-MIS-61 · Brooklyn M08–M16 · 21.12.2026, 05:21 MEZ

**Teilweise · bereit zur Integration** auf `agents/opencode-astra-r61-story`, Basis `01a2ad9e`, Spiellogik bis `8598a041`. `c23ba3f3` enthält allein den vereinbarten Tab in `street_encounter_system.gd`; bei Integration den neueren Weltstand behalten. `d6bf42d0` lädt Bankressourcen erst bei Spielbeginn der Mission. Kein Merge/Push.

- Ein NY-Profil: M07-Verkauf → M08-Lieferung und 80/20 ($2.500 → $2.000/$500) → M09 begehbarer Schalterraum, zwei Verluste, Flucht → Farm und Überfall → beide Lager, Entführung und Absage → gegnerische Kartelle im Depot, Gold und Fahndung → FBI-Beleg → beide Bosse und Sam → Familie, Abspann, zurück in Brooklyn. Die bisherigen Kennungen bleiben erhalten. Inszenierung, Dialoge, Beträge und kurze Abspanntexte sind **DRAFT – owner review**, Sams Schicksal bleibt offen.
- **Abhängigkeit:** Welt-Commit `3ea3cb36` mitnehmen. `Story.checkpoint_for_save()` liefert die letzte sichere Momentaufnahme für `WorldRoot._world_data().story_checkpoint`; nur nichtleere Werte übernehmen. `_write_world(data)` schreibt Flag, Auszahlung und Löschung des Checkpoints gemeinsam. Abbruch während der Fehlermeldung mit Interagieren (E/Y) kehrt ohne Lohn zum Marker zurück; sonst automatischer Retry. `a5e15116` ist ausschließlich der Pause-Test.
- Lokale Godot-4.7.2-Läufe (`nice -n 15`, headless, 60 Hz, je ein `UW_SAVE_DIR`). Basis-Tests: `test_world_ny` 39, `test_story_ny_finale` 22, `test_bank_camera_return` 8, `test_finale_camera_retry` 10. Neue Tests: `test_story_ny_packs` 16, `test_story_ny_checkpoint` 49 inkl. blockierter atomarer Zahlung und Wiederholung, `test_story_ny_return` 102 inkl. Tod in M10–16 und Laden nach dem Abspann, `test_story_ny_pause` 13. Pause ohne den Welt-Hook erwartungsgemäß rot (3 Fehler).
- Testkopie im Worktree: unveränderte Welt-Skripte und Jobdaten aus `5314a847`, `MissionManager` aus `096de036`, übrige Logik aus `8598a041`. Kein vollständiger Merge. Logs unter `Tests/logs/r61-story/`: `newer-story_ny_{pause,return}.log`, `blocked.log`, `final-{stop-at-pickup,from-pickup}.log` (zwei Prozesse mit gemeinsamem Testprofil), `combined-*.log`, `pad2-world_ny.log`, `depot-final.log`, `pause-{base,checkpoint}.log`, `packs-loader.log`, `pad-final-*.log`.

`e793af0e` blockiert im isolierten Profil die temporäre Datei des atomaren Schreibers. Vor der Wiederholung bleiben Saldo, Flag und Liefercheckpoint unverändert; danach wird genau einmal bezahlt. Getrennte Godot-Prozesse: 13 + 36 Prüfungen. Summe der acht gezielten Läufe aus den genannten Teilständen: **259 PASS, 0 FAIL, 0 Engine-/Skriptfehler, 1 Warnung**. `final-blocked.log` belegt den zusammenhängenden 49er-Lauf.

| Debug-Gegenprobe | Exit | Fehlgeschlagene reguläre Prüfungen |
|---|---:|---:|
| `UW_STORY_SABOTAGE=1` | 1 | 2 |
| `UW_ACTIVITY_SABOTAGE=checkpoint` | 1 | 3 |
| `UW_CH2_SABOTAGE=packs` | 1 | 6 |
| `UW_CH2_SABOTAGE=reach`, `share`, `resume`, `lobby`, `crew`, `replay` | je 1 | je 1 |
| `UW_CH2_SABOTAGE=truce`, `captors` | je 1 | je 1 |
| `UW_CH2_SABOTAGE=credits`, `commit` | je 1 | je 2 |

**Grenzen:** Pad-Tastensignale in Godot simuliert, Wege u. a. zum Lieferwagen, durch den Bankeingang und nach Hause per Bewegungseingabe. Lange Strecken, Kampfschaden, Profilstartpunkte und einzelne Fahrzeugzustände gesetzt. Kein vollständiger Eingabe-Durchlauf ab Hauptmenü, kein physischer Controller, keine GPU-/Art-/Balance-Abnahme und kein Gesamtgate. Bank/Farm nutzen vorhandene Bauteile; finale Ausstattung, Blickachsen und Sichtbarkeit offen. Der M08/09-Lauf meldet beim Beenden trotz Audio-Shutdown eine ObjectDB-Warnung (`RefCounted`, Referenzzahl 0); Ursache offen.
