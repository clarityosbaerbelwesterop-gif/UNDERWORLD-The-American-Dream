# Bericht T-OW-07 – Wetter: Regenschauer in der offenen Welt

**Autor:** Claude Code · **Datum:** 2026-11-30 · **Status:** READY FOR REVIEW · **Basiert auf:** #62

## Was
- **`Weather`** (`Scripts/world/weather.gd`): Trockenphasen von 4–9 Minuten wechseln mit Schauern von 2–4,5 Minuten. In NY regnet es öfter (45 %) als in LA (15 %).
- **Bei Regen:**
  - `FX_Rain` folgt der Kamera.
  - **Nasser Film auf den Straßen:** Der Asphalt wird dunkler und glänzender (Rauheit 0,90 → 0,08). Betroffen sind die geteilten Straßenmaterialien und alle Straßen- und Betonmaterialien in geladenen Zellen. Neu ist dafür `MaterialPass.wet()` für ein einzelnes Material: Die MultiMesh-Straßen haben keinen Materialnamen für die Schlüsselregeln.
  - Das Licht wird gedimmt (−55 %) und der Nebel dichter (+160 %), über `TimeOfDay.weather_light` und `weather_fog`.
  - Der Verkehr fährt langsamer (−25 %), es sind weniger Menschen draußen (−45 %).
  - Jason kommentiert den Regen.
- **Nach dem Regen** trocknen die Straßen langsam ab (2 Minuten).

## Tests
- `test_weather.gd`: **6/6 PASS.** Schauer, nasse Straßen, Partikel um die Kamera, Sonne gedimmt, Verkehr und Fußgänger reagieren, Abtrocknen.
- Gegenprobe `UW_WEATHER_SABOTAGE=1`: FAIL, wie vorgesehen.
- Render: `Docs/Reports/renders_ow07/LA_Street_rain_2100.png` (Regennacht).

## Ehrlich offen
- Die Regenpartikel sind auf lavapipe kaum sichtbar. Ein einzelner heller Streifen im Bild ist offen (Prüfung auf einer GPU).
- Keine Pfützen-Decals, keine Spiegelungen (SSR aus), keine Scheibenwischer.
- Story-Missionen setzen kein Wetter.
