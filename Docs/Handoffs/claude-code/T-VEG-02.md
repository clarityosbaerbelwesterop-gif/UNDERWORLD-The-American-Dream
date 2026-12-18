# T-VEG-02 – Brooklyner Straßenbaum: London-Platane (GPU-Bericht Punkt 9, Rest)

**Paket:** C12 (Vegetation, Look) · **Stand:** READY FOR REVIEW (Blockout) · **Datum:** 2026-12-14

## Warum
GPU-Abnahme Punkt 9: „Pinien statt Straßenbäume“.
- In den Brooklyner Baumscheiben steht `SM_Veg_OakTree_01`, die kalifornische Küsten-Eiche aus T-VEG-01. Sie hat einen schiefen Stamm und eine breite, flache Krone und liest sich im Bild wie ein Schirm.
- Der typische Straßenbaum in Brooklyn ist die London-Platane. Sie hat einen geraden Stamm mit Tarnflecken (creme, oliv, grau) und eine hohe, runde Krone.
- Die Auswahl in `build_world_la.gd` gehört L9. Ich liefere das Asset und eine Anfrage (`Docs/Handoffs/REQ_L9_NY_STREET_TREE.md`).

## Was sich geändert hat
| Datei | Änderung |
|---|---|
| `Tools/underworld_pipeline/props/vegetation.py` | Neues Asset `SM_Veg_PlaneTree_01` (`plane_tree`, Seed 4104) und das Rindenmaterial `bark_plane`. Die Rinde ist ein erzeugtes Material (`_gen_plane_bark`): Die feine Schuppung kommt aus dem Poly-Haven-Scan, darüber liegen erzeugte Platten (alt braun, grau, oliv, frisch creme), die Platten-Ränder gehen auch in die Normal- und Rauheitskarte. Materialien, die nicht in `kit.MATERIALS` (L9) stehen, trägt `vegetation.py` selbst ein (`setdefault`, L9s Tabelle bleibt unberührt). |
| `Tools/underworld_pipeline/fetch_sources.py` | Neue Gruppe `vegetation` (`forest_leaves_02`, `bark_brown_02`, `bark_platanus`). |
| `Blender/Source/Environment/Vegetation/SM_Veg_PlaneTree_01/` | Quelle (.blend, LFS). |
| `Assets/Environment/Vegetation/SM_Veg_PlaneTree_01/` | Export: glb, Manifest, Validierung, Vorschau, von Godot extrahierte Texturen. |
| `GodotProject/Tests/test_street_tree.gd` (neu, im Gate) | Die Platane an allen 443 Brooklyner Baumscheiben gegen die echten 801 Häuser, die Fahrbahn und die Laufline der Fußgänger; 7 Prüfungen, 3 Sabotage-Arten (siehe unten). |
| `GodotProject/Tests/tools/capture_street_tree.gd` (neu) | Vorher/Nachher im selben eingefrorenen Bild: Die Bordstein-Eichen werden zur Laufzeit durch die Platane ersetzt, genau so, wie die Anfrage an L9 es vorschlägt. |
| `Docs/Handoffs/REQ_L9_NY_STREET_TREE.md` (neu) | Anfrage an L9: Auswahl, Drehung zur Straße, Maßstab, Zellen neu bauen. |
| `Docs/ASSET_LICENSES.md`, `Docs/ASSET_REGISTRY.md` | Lizenz `bark_platanus` (CC0, Dimitrios Savva, am 14.12. an der Poly-Haven-API geprüft); Register-Zeile. |

## Gebaut für die Straße
- Alle 801 NY-Gebäude stehen mit der Fassade 9 m von der Straßenmitte, die Baumscheiben 6 m. Zur Fassade bleiben also 3 m.
- Die erste Fassung hatte eine runde Krone mit 5,6 m Radius und hätte in jede Fassade geragt. Darum hängt die Krone jetzt über die Straße. Zur Hauswand ist sie zurückgeschnitten, wie bei echten Straßenbäumen.
- Der Test hat zwei Nachbesserungen erzwungen:
  - **Krone 20 cm weiter zurück** (`BACK_LIMIT` 3,1 → 2,9 m). Die vereinfachten LOD1/LOD2 reichen 4–7 cm weiter als LOD0. Mit 3,1 m blieben deshalb nur 3 mm bis zur Hauswand; jetzt sind es 16 cm.
  - **Stamm-Kollision passend zur Rinde.** Vorher war es eine Box mit 0,62 m Seitenlänge, ihre Ecken standen 13 cm neben der Rinde in der Luft. Jetzt sind es zwei Boxen mit 0,5 m, die zweite um 45° gedreht: ±4 cm um den Stamm.
- Die Rinde las sich im ersten Bild (NY-Dunst, bedeckt) wie eine Birke: fast weiß mit dunklen Punkten. Die Plattenfarben liegen jetzt eine Stufe dunkler und enger beieinander, die cremefarbenen Flecken sind seltener. Die Textur ist im Mittel ein mittleres Graubraun (linear etwa 17 % Helligkeit, im Bereich echter Platanenrinde).
  - Im NY-Bild wirkt die Rinde trotzdem hell. Ursache ist die Belichtung der ganzen Szene, nicht das Asset: Die Fassaden-Texturen sind 2–15× zu dunkel, die Belichtung gleicht das aus, und alles Helle läuft in die Sättigung (auch die Gehwege sind fast weiß, GPU-Bericht Punkt 4, `REQ_L9_FACADE_ALBEDO.md`). Ich dunkle die Rinde darum nicht weiter ab, sonst ist sie nach der Fassaden-Korrektur zu dunkel.
- Das Laub war im ersten Bild fast schwarz. Ursache: Die Blatt-Textur `forest_leaves_02` ist ein brauner Laub-Scan, die erste Tönung ergab nur etwa 7 % Helligkeit. Die Tönung ist jetzt ein mittleres Sommergrün (Textur × Tönung im Mittel sRGB 0,30 / 0,40 / 0,14, linear etwa 12 %). Das Laub ist damit heller und grüner als bei der Eiche (`oak_leaves`, L9-Tabelle, unverändert).

| Maß (in Godot gemessen, alle LODs) | Maßstab 1 | Maßstab 0,8–0,9, ±0,17 rad (Vorschlag) |
|---|---|---|
| Höhe | 11,4 m | 9,1–10,3 m |
| Krone ab | 4,7 m | 3,8–4,2 m |
| Krone hinter dem Stamm (Fassadenseite) | 2,90 m (LOD1/2: 2,94 m) | höchstens 2,84 m, 16 cm vor der Fassade |
| Krone über die Straße | 5,9 m | 4,7–5,3 m, tiefster Teil über der Fahrbahn 3,97 m |
| Dreiecke | 4.288 / 2.134 / 1.055 (LOD0/1/2), Budget 10.000 | |
| Kollision | nur der Stamm, zwei Boxen 0,5 × 0,5 × 3,4 m (0° und 45°) | ≤ 0,37 m von der Achse; Laufline 0,40 m entfernt (Fußgänger-Radius 0,35 m) |

## Nachweis
- `Tools/uwp export --profile gate` → **PASS**, 0 Fehler, 0 Warnungen; Godot-Import ohne Fehler.
- **`test_street_tree.gd` → PASS (7 Prüfungen, ~6 s).** Er lädt alle 16 NY-Zellen und stellt die Platane an jede der 443 Bordstein-Baumscheiben, in 10 Extremlagen der vorgeschlagenen Platzierung (4.430 Platzierungen).

  | Prüfung | Ergebnis |
  |---|---|
  | Häuser | Kein Teil im Haus oder näher als 10 cm daran (Krone höchstens 2,84 m hinter dem Stamm, Fassade 3,00 m) |
  | Fahrbahn | Nichts tiefer als 2,92 m (Lieferwagen 2,42 m + 0,5 m); tiefster Teil 3,97 m |
  | Gehweg | Laufline frei: 0,40 m ≥ 0,35 m |
  | Kollision | nur am Stamm |
  | Budget | eingehalten |

  Setzt L9 die Platane, prüft der Test die echten Transformationen aus den Zellen.
- **Sabotage** (`UW_TREE_SABOTAGE`, nur Debug-Builds), jede Art einzeln gegengeprüft:

  | Art | Ergebnis |
  |---|---|
  | `oak` (die heutigen Eichen, wie die Zellen sie setzen) | **FAIL (3)**: 44 Eichen stecken bis 0,35 m in Hauswänden (54 näher als 10 cm); Äste bis 2,31 m über der Fahrbahn, der Lieferwagen fährt durch die Krone; Stamm bzw. Kollision auf der Laufline (0,00 m) |
  | `turned` (Krone zum Haus) | **FAIL (1)**: 3.987 von 4.430 Platzierungen im Haus, bis 2,63 m tief |
  | `big` (Maßstab 1,15) | **FAIL (2)**: 3.230 Platzierungen im Haus; Stamm zu nah an der Laufline (0,29 m) |
- Bild: `Docs/Reports/renders_gpu/T-VEG-02/street_tree_before_after_fwdplus_lavapipe.jpg`. Forward Plus / Vulkan / lavapipe (CPU), Versandrenderer, **keine** GPU-Leistung.

## Ehrliche Grenzen
- **Blockout, etwa 3/5.** Die Krone besteht aus Blattmassen (wie bei Eiche und Büschen aus T-VEG-01). Blatt-Karten mit Alpha und ein Impostor für die Ferne fehlen.
- Kein unabhängiges Review; gesehen nur auf lavapipe.
- Im Spiel ändert sich erst etwas, wenn L9 die Auswahl tauscht.
- Die 10-cm-Regel misst gegen die Hülle (AABB) jedes Hauses. Treppen, Gesimse und Erker sind also eingerechnet. Ein Haus mit Lücken in der Hülle wird damit eher zu streng als zu locker geprüft.
