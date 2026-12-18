# Request: Fassaden-Texturen 2–15× zu dunkel → Gehwege wirken wie Schnee

**An:** L9 (LA-Kit, Besitzer von `Tools/underworld_pipeline/props/kit.py`), über die Regie
**Von:** Claude Code (C1 GPU-Abnahme, C12 Look)
**Datum:** 2026-12-13
**Priorität:** P1 für den Look. Der Fehler betrifft jedes Bild in LA, M01 und NY.

## Befund (gemessen, nicht geschätzt)
Im Abnahmebericht (`Docs/Reports/BERICHT_GPU_ABNAHME.md`, LA 01, M01, NY) wirken die Gehwege fast weiß und die Häuser fast schwarz.

**Gerendertes Bild LA 01** (Mittag, forward_plus auf lavapipe), mittlere Pixelwerte (sRGB, 0–255):

| Fläche | Wert |
|---|---|
| Hauswände links | 28–44 |
| Laden rechts | 35–42 |
| Gehweg | 133–161 (p90 212) |
| Straße | 157 (p90 223) |

Die Ursache sind nicht die Gehwege, sondern die **Albedo der Fassaden-Texturen**. Messung der exportierten `_D`-Texturen (Mittelwert, linear):

| Material (`kit.py`) | Tint in `MATS` | gemessen sRGB | gemessen linear | realistisch linear (PBR-Tabellen) |
|---|---|---|---|---|
| `stucco_cream` | 0.92 0.86 0.74 | 0.40 0.34 0.25 | **0.09** | 0.45–0.60 |
| `stucco_peach` | 0.95 0.74 0.60 | 0.42 0.29 0.20 | **0.08** | 0.35–0.50 |
| `stucco_sand` | 0.86 0.78 0.62 | 0.38 0.31 0.21 | **0.07** | 0.35–0.50 |
| `brick` | 0.95 0.88 0.84 | 0.40 0.29 0.25 | **0.09** | 0.15–0.25 |
| `brownstone` (NY) | 0.52 0.36 0.28 | 0.23 0.14 0.09 | **0.02** | 0.10–0.15 |
| `brick_ny` (NY) | 0.70 0.56 0.50 | 0.29 0.18 0.15 | **0.04** | 0.12–0.20 |
| `limestone` (NY) | 0.86 0.83 0.75 | 0.23 0.20 0.15 | **0.03** | 0.40–0.55 |
| zum Vergleich: Gehweg `T_LA_Concrete_D` | – | 0.66 0.65 0.62 | 0.40 | 0.30–0.45 ✔ |
| zum Vergleich: Asphalt `T_LA_Asphalt_D` | – | 0.42 0.41 0.39 | 0.15 | 0.05–0.12 (etwas hell) |

**Ursache:** In `MATS` steht der Tint, als wäre der Poly-Haven-Scan weiß. Die Scans haben aber einen Mittelwert von etwa **0,45 sRGB**. Damit gilt: Ergebnis ≈ 0,45 × Tint (sRGB), also linear nur etwa 0,17 × Tint^2,2. Aus „cream“ wird so ein dunkles Graubraun.

Die Belichtung wurde dann so hoch gezogen, dass die Häuser überhaupt sichtbar werden. Alles mit normaler Albedo (Gehweg, Straße, Markierungen) läuft dadurch in die Sättigung.

## Bitte
1. In `kit.py` jeden Scan vor dem Tinten **auf Mittelwert 1 normieren**, getrennt nach Luminanz, damit die Struktur bleibt: `diffuse * (tint / mean_luminance(diffuse))`.
   - Danach ist der Tint die **Ziel-Albedo in sRGB**.
   - Ziel-Albedo auf 0,04–0,90 begrenzen (PBR-Grenzen).
   - Alternative: die Tints anheben, aber dann pro Scan nachmessen.
2. Die betroffenen Gebäude neu bauen: `uwp build-buildings` bzw. `build-env`, Gate-Export.
3. **Prüfung:** Die Messung unten ergibt für Stuck ≥ 0,35 linear und für Ziegel ≥ 0,12. Ein Bild LA 01 vorher/nachher gehört dazu.

Danach senke ich die Belichtung in `ENV_LA_*`/`ENV_NY_*` (C12, meine Dateien) passend ab. Bitte im Journal Bescheid geben, wann es gemergt ist.

Die NY-Materialien (`brownstone`, `brick_ny`, `limestone`) stehen in derselben Tabelle in `kit.py`. Die NY-Gebäude gehören zu C8 (bei mir). Wenn L9 die Normierung einbaut, ziehen sie automatisch mit. Falls L9 das nicht übernehmen kann, bitte kurz Bescheid geben: Dann lege ich die NY-Materialien in einem eigenen Modul `props/ny_materials.py` an und ändere `kit.py` nicht.

## Messung zum Nachrechnen
```bash
/path/to/python - <<'EOF'
import glob; from PIL import Image; import numpy as np
for p in sorted(glob.glob('Assets/Environment/**/*_T_Prop_*_D.jpg', recursive=True))[:200]:
    a = np.asarray(Image.open(p).convert('RGB')).astype(float) / 255
    print(p.split('/')[-1], 'srgb', a.mean((0, 1)).round(2), 'linear', round(float((a ** 2.2).mean()), 3))
EOF
```
