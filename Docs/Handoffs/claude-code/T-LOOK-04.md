# T-LOOK-04 – Dunst: LA nicht mehr „Mars“, New York nicht mehr milchig (GPU-Bericht Fehler 6)

**Paket:** C12 (Look) · **Stand:** READY FOR REVIEW · **Datum:** 2026-12-14
**Look-Abnahme durch Bärbel:** offen. Das hier ist ein Vorschlag mit Vorher-Nachher-Bildern, kein abgenommener Look.

## Warum
GPU-Abnahme Fehler 6:
- Das LA-Luftbild am Abend war in orangen Nebel getaucht („Mars“).
- New York lag unter milchigem Nebel.

Gemessen als Sichtweite (Abstand, ab dem ein Gebäude nur noch 2 % Kontrast hat: V = 3,912 / Nebeldichte):

| Preset | Nebeldichte | Sichtweite | Nebelanteil bei 200 m |
|---|---|---|---|
| LA Abendlicht (vorher) | 0,0028 | **1,4 km** | 43 % |
| NY bewölkt (vorher) | 0,0040 | **1,0 km** | 55 % |
| LA Mittag (unverändert, Vergleich) | 0,0014 | 2,8 km | 24 % |

Das LA-Abendlicht war also doppelt so neblig wie der Mittag. New York war fast dreimal so neblig. Dazu war die LA-Nebelfarbe stark gesättigt orange (Sättigung 0,57).

## Was sich geändert hat
| Datei | Änderung |
|---|---|
| `Assets/Environments/ENV_LA_GoldenHour.tres` | Nebeldichte 0,0028 → **0,0012** (Sichtweite 3,3 km). Nebelfarbe (0,92 / 0,62 / 0,40) → **(0,86 / 0,71 / 0,57)**: warm statt orange, Sättigung 0,57 → 0,34. Sonnenstreuung (0,45) bleibt: Zur Sonne hin glüht der Dunst weiter golden. |
| `Assets/Environments/ENV_NY_Overcast.tres` | Nebeldichte 0,0040 → **0,0018** (Sichtweite 2,2 km). Farbe bleibt kühles Grau. |
| `Scripts/world/time_of_day.gd` | Gegenprobe `UW_HAZE_SABOTAGE=1` (nur Debug-Builds): Nebel × 2,5, also wieder der alte Dunst. |
| `Tests/test_look_haze.gd` (neu) | 10 Prüfungen am **laufenden Spiel** (siehe unten). |
| `Tests/tools/capture_haze.gd` (neu) | Vorher-Nachher-Bilder mit festgehaltener Uhr, trocken, ohne HUD. |

Nicht geändert:
- Die Nacht-Presets. Sie wurden nicht kritisiert, die leuchtenden Dächer nachts sind Fehler 15, ein eigenes Paket.
- Die Belichtung. Die weißen Gehwege und Fassaden hängen an den zu dunklen Fassaden-Texturen von L9 (Fehler 4, `REQ_L9_FACADE_ALBEDO.md`). Die Belichtung korrigiere ich erst danach.

## Nachweis
- `test_look_haze.gd` liest den Nebel, den der Spieler wirklich sieht: `TimeOfDay` mischt die Presets über den Tag, `Weather` verdichtet den Nebel bei Regen.
  - **Mit den alten Werten: FAIL (7).** Der Test fängt den Fehler also. LA 17:18 / 18:36 / 06:47 zeigten 1,9 / 1,4 / 1,4 km, NY 10–16 Uhr 1,0 km, die Nebelfarbe hatte Sättigung 0,57.
  - **Mit den neuen Werten: PASS (10).** LA 12:00 2,8 km · 17:18 3,0 km · 18:36 3,3 km · 06:47 3,3 km (Grenze 2,5 km). Nebelfarbe Sättigung 0,34 (Grenze 0,40). Regen 1,1 km gegen 2,8 km trocken: Der Nebel wird dichter, die Straße bleibt lesbar (Grenze 0,9 km). NY 10/13/16 Uhr 2,2 km (Grenze 1,8 km).
  - **Sabotage** `UW_HAZE_SABOTAGE=1` → **FAIL (8)**.
  - 0 Engine-Fehler.
- **Regression** (Hauptbaum, je 0 Engine-Fehler): `test_time_of_day` 8, `test_weather` 6, `test_look` 35, `test_world_audio` 23 – alle PASS. Volles Gate: siehe Journal.
- **Bilder:** `Docs/Reports/renders_gpu/T-LOOK-04/haze_before_after_fwdplus_lavapipe.jpg` – links vorher, rechts nachher, je 5 Einstellungen (LA Luftbild und Straße 18:36, LA Mittag als Kontrolle, NY Luftbild und Brownstone-Straße 13:00). Uhr festgehalten, trocken, ohne HUD, Jason ausgeblendet. Forward Plus / Vulkan / lavapipe (CPU), Versandrenderer, **keine** GPU-Leistung.
  - Aufgenommen mit `Tests/tools/capture_haze.gd`: „vorher“ im Worktree `e955bbb` (alte Werte), „nachher“ im Hauptbaum. Das Skript druckt je Bild die gemessene Nebeldichte und Sichtweite (`[HAZE_SHOT]`): LA 18:36 0,0028 → 0,0012 (1,4 → 3,3 km), LA 12:00 0,0014 in beiden, NY 13:00 0,0040 → 0,0018 (1,0 → 2,2 km).
  - Mein Eindruck (keine unabhängige Bewertung): LA wirkt nicht mehr wie „Mars“, die Häuser bis zu den Hügeln sind lesbar. Der Himmel bleibt am Horizont rosa-orange. New York ist klarer, wirkt aber weiter blass, siehe Grenzen.

## Ehrliche Grenzen
- Gesehen nur auf lavapipe (CPU). Nebel rechnet lavapipe wie eine GPU, die Farben sind also aussagekräftig. Auf einem echten Monitor hat es aber noch niemand angeschaut.
- Es gibt **keine unabhängige Bewertung**. Die Grenzwerte (2,5 km, 1,8 km, Sättigung 0,40) sind meine Wahl, begründet mit der Messung oben. Bärbel entscheidet den Look.
- Der Himmel am Horizont ist am Abend rundum orange (prozeduraler Himmel). In großer Ferne färbt er den Dunst weiter orange. Ein Himmel, der nur zur Sonne hin glüht, wäre ein eigenes Paket.
- New York bleibt sehr hell. Das liegt an der Belichtung (2,5) und an den dunklen Fassaden-Texturen, siehe oben.
