# T-UI-04 – Minikarte zeigt die gebaute Stadt und dreht mit der Kamera (GPU-Bericht Fehler 10)

**Paket:** C9 (UI) · **Stand:** READY FOR REVIEW · **Datum:** 2026-12-14

## Warum
GPU-Abnahme Fehler 10: Die Minikarte war ein Platzhalter-Raster. Sie zeigte graue Linien im 84-m-Takt, aber weder Gebäude noch Gehwege noch Bezirke. Sie war immer genordet, egal wohin die Kamera schaute.

## Was sich geändert hat
| Datei | Änderung |
|---|---|
| `Scripts/ui/world_hud.gd` (`class Minimap`) | **Neu gezeichnet:** Grund, Gehweg-Fläche des Bezirks, Grundstücke nach Bezirksfarbe (LA: Crestmont, Harbor, Downtown, East Hollow; NY: Park Slope, Flatbush, BK Downtown, Waterfront), 10-m-Fahrbahnen in beide Richtungen, **jeder Gebäude-Grundriss** aus dem Builder-JSON (`rect` = Ecke + Größe; LA 562, NY 801).<br>**Kamera-Mitdrehung:** Was die Kamera ansieht, ist oben. Gezeichnet wird mit einer einzigen Transformation in Metern (`draw_set_transform(Mitte, rot, k)`) und nur, was im Kartenausschnitt liegt.<br>**N-Marke** am Rand.<br>**Spielerpfeil** relativ zur Karte.<br>**Reichweite** 150 m zu Fuß, öffnet sich im Auto bis 240 m (ab 30 m/s).<br>**Blips** (Nebenjobs, Story, Ziel, Krankenhaus, Polizeiwache, Polizei) über `map_point` mit derselben Drehung. |
| `Scripts/ui/uw_settings.gd` | Neue Einstellung `minimap_rotate` (Standard an), Zeile „Minimap turns with the camera (off = north up)“ im Display-Teil der Optionen. Alte Settings-Dateien bekommen automatisch den Standard. |
| `Tests/test_minimap.gd` (neu) | 18 Prüfungen (siehe unten). |
| `Tests/tools/capture_minimap.gd` (neu) | In-Engine-Bild, LA mittags, Kamera 55° aus Nord, einmal mitdrehend, einmal genordet. |
| `Tests/tools/audit_lods.gd` (neu, kein Gate-Test) | LOD-Prüfung für alle .glb eines Ordners. Gefunden dabei: Jasons kaputte LODs, siehe `REQ_L12_JASON_LOD.md`. |

## Nachweis
- `test_minimap.gd`: **18/18 PASS**.
  1. Ausrichtung: 8 Blickrichtungen, „vorn ist oben“ und „rechts ist rechts“ (nicht gespiegelt), jeweils 0,000 px Abweichung. N-Marke oben bzw. links, wenn man nach Osten schaut. Einstellung an/aus wirkt. Die Options-Zeile existiert.
  2. Reichweite: 150 / 195 / 240 m.
  3. Grundrisse: LA 562/562, NY 801/801 auf der Karte, keiner auf einer Straße.
  4. In der echten LA-Welt: Die Karte folgt der aktiven Kamera (−1,571 rad nach Osten), genordet bei „aus“, 150 m zu Fuß.
- **Sabotage** (`UW_MINIMAP_SABOTAGE`, nur Debug-Builds):

  | Modus | Ergebnis | gescheiterte Prüfungen |
  |---|---|---|
  | `rotation` (oder `1`), Karte dreht falsch herum | FAIL (5) | Ausrichtung, rechts/links, N-Marke, Einstellung, Live-Karte |
  | `footprints`, `rect` als Mitte gelesen | FAIL (2) | LA 341, NY 466 Grundrisse auf Straßen |

- **Regression** (Hauptbaum, alle PASS, 0 Engine-Fehler): `test_settings` 49, `test_hud_scale` 53, `test_hud` 43, `test_world_systems` 17, `test_world_ny` 37, `test_story_world` 31, `test_boot` 7.
- **Bilder** (Forward Plus / Vulkan / lavapipe (CPU), Versandrenderer, **keine** GPU-Leistung), `Docs/Reports/renders_gpu/T-UI-04/`:
  - `minimap_before_after_fwdplus_lavapipe.jpg`: alt (Raster) neben neu (mitdrehend, genordet);
  - `minimap_heading_up_fwdplus_lavapipe.jpg`: ganzes Bild 1920×1080.

## Ehrliche Grenzen
- Gesehen nur auf lavapipe (CPU). Auf einer echten GPU hat es niemand angeschaut. Es gibt keine unabhängige Bewertung von Lesbarkeit und Farben.
- Die Grundrisse sind Rechtecke aus dem Builder. Gebäude mit Innenhof oder L-Form erscheinen als volles Rechteck.
- Gehwege an Straßenkreuzungen sind die Bezirksfläche, keine eigene Geometrie. Brücken, Wasser und Hügel (San Ardo) zeichnet die Karte nicht.
- Keine Legende, kein Zoom per Taste, keine große Karte (Pausenmenü). Das wäre ein eigenes Paket.
- Die Glättung der Reichweite ist an die Bildrate gekoppelt (Lerp 0,05 je Bild). Bei 30 fps öffnet sie halb so schnell. Das ist kosmetisch.
