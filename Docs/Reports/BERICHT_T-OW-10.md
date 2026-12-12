# Bericht T-OW-10 – Verkehr friert nach einem freigegebenen Auto für immer ein

**Stand:** 2026-12-11 · **Branch:** `claude/t-ow-10-traffic-freed-car` · **Status:** zur Prüfung (Bot 1 merged)

## Fehler

Beim Test von T-AUD-02 stand 7034-mal im Log: „Trying to assign invalid previously freed instance“,
`traffic_system.gd:58`, einmal pro Physik-Frame.

```gdscript
for d in drivers.duplicate():
    var car: Vehicle = d["car"]      # <- bricht hier ab, wenn das Auto schon freigegeben ist
    if not is_instance_valid(car):   # <- wird nie erreicht
        drivers.erase(d)
```

Eine typisierte Zuweisung eines freigegebenen Objekts ist in GDScript ein Laufzeitfehler. Die Funktion bricht
ab, bevor die Prüfung darunter greift. Der kaputte Eintrag bleibt in der Liste, und das passiert in jedem Frame
wieder. Folge: **Kein Verkehrsauto wird mehr gelenkt, und es spawnt keines mehr, bis zum Neustart.**

Auslöser ist jedes Freigeben von außen, zum Beispiel ein Skript oder eine Szene, die ein Auto entfernt.

## Behebung

Freigegebene Autos werden **zuerst** aus `drivers` gefiltert, wie es `WantedSystem` für Streifenwagen schon tut
(Zeile 122). Danach ist die typisierte Zuweisung sicher.

## Nachweis

`Tests/test_world.gd`, Teil C (Verkehr): Ein Auto wird von außen mit `free()` entfernt. Nach 3 s dürfen keine
veralteten Einträge übrig sein, und der Verkehr läuft weiter.
- **Ohne Fix:** FAIL – 1 veralteter Eintrag, 751 Meldungen „previously freed“ bis Testende.
- **Mit Fix:** PASS – 0 veraltete Einträge, 0 Meldungen; `test_world` insgesamt PASS.

Dieselbe Schleife im Test wies vorher ebenfalls zu, bevor sie prüfte. Das ist korrigiert.

## Offen

Welche Stelle im Spiel ein Verkehrsauto von außen freigibt, ist nicht eindeutig geklärt. Möglich sind das
Entladen von Zellen und das Aufräumen nach Missionen. Der Fix macht das System gegen **jede** solche Stelle robust.
