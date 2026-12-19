# T-OW-13 · Auftragsabschluss und Kampagne

19.12.2026, 20:39 MEZ · Teilstand. Vorher speicherte `add_cash()` vor dem Eintrag in `completed_jobs`. Ein Neustart nach der Auszahlung konnte daher das Geld, aber nicht den Abschluss zeigen. Jetzt werden Geld, Auftrag, Laufnummer und verbleibende Sperrzeit mit derselben atomaren Datei geschrieben. Erst nach Erfolg werden die Werte im Spiel und auf dem HUD sichtbar. Pro Auftrag genügt ein Zähler, auch bei vielen Wiederholungen. Bei Taxis zählt jede bezahlte Fahrt; erst die letzte schließt die Schicht ab. Beim ersten Brooklyn-Start wandern die Auftragsdaten des Profils mit. Die neuen Felder sind in alten Spielständen optional.

Godot 4.7.2 headless, 60 feste Schritte/s, eigene Testordner. Für den Kurier wurden die Zielpositionen gesetzt. Die Prüfung umfasst erneutes Laden der Welt, einen doppelten Rückruf, einen bereits bezahlten Lauf und einen echten Schreibfehler am temporären Dateipfad. Der Wechsel nach Brooklyn prüft beide Dateien, nicht die Flugstrecke. Beim Entladen wartet der Test auf die angeforderten Stadtzellen. GPS wartet nach der Taxifahrt auf den folgenden Storymarker. Beide Läufe danach ohne die vorherigen ObjectDB-Warnungen.

| Prüfung | Normal | Gegenprobe | Exit / Fehler |
|---|---:|---|---:|
| `activity_state` | 23 | `UW_ACTIVITY_SABOTAGE=duplicate` | 1 / 3 |
| `world_ny` | 39 | `UW_JOBS_SABOTAGE=1` | 1 / 2 |
| `gps` | 32 | `UW_GPS_SABOTAGE=shortcut` | 1 / 11 |
| `campaign_slots` | 32 | `UW_SLOTS_SABOTAGE=city`, `alias` | 1 / 3, 1 / 18 |
| `world_systems`, `respawn` | 18, 18 | – | – |

Protokolle `/tmp/opencode/astra-{jobs47-ZWEWpO,state45-9dzFtx,gps44-frn5p4,regress44-PW0lkc,state44-PkMzhd}`. Bei fehlendem Taxi endet die Gegenprobe jetzt mit einem Testergebnis statt einem Zugriff auf `null`. In der Gegenprobe `city` gab es noch eine Warnung beim Beenden. Die Abrechnung ist kein Speicherpunkt mitten in einer Fahrt oder einem Überfall.

## T-OW-14 · Überfall am Geldtransport zweier Brooklyn-Filialen

Beide Angebote erscheinen nach M06. Der erste Druck auf die Interaktion zeigt die Bedingungen; Weggehen vor dem zweiten Druck ist folgenlos. Erst die Bestätigung löst die Fahndung aus. Die Beute wird am markierten Übergabeort nach erfolgreicher Flucht gutgeschrieben. Die zweite Tasche bringt mehr Geld und eine höhere Fahndung. Die Aufträge nutzen denselben `Wanted`- und `SideJobs`-Knoten wie die restliche Kampagne. Beide Standorte wurden gegen die tatsächlichen Gehwegkollisionen geprüft. Die Gebäudehülle ist geschlossen; der Überfall findet auf dem Vorplatz statt. Die Bankhalle und die reguläre Fluchtfahrt sind weiterhin offen.

`/tmp/opencode/astra-bank53-AJh4Gj`: 30/30 Prüfungen bei 60 festen Schritten/s. Die Wegstrecken sind durch Umsetzen vorbereitet, die Interaktion läuft über die Eingabe. Norden: 4.500 → 7.000 Dollar nach Ausweichen und Übergabe. Süden: Tod mit Beute führt zum Krankenhaus, gespeichert 6.900 Dollar. `UW_BANK_SABOTAGE=silent` und `UW_PLAYTHROUGH_SABOTAGE=1` jeweils Exit 1, ein Fehler: Alarm bzw. Annahme. Danach `activity_state`, `gps`, `world_ny`, `world_systems` 112/112 (`/tmp/opencode/astra-safety53-7LxSX5`).
