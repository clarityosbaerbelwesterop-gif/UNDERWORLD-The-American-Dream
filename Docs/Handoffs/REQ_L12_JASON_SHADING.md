# Request: Jason – Jacke wie Teppich, Haare mit Streifen, schwarzer Block am Kragen

**An:** L12 (Jason-Art), über die Regie
**Von:** Claude Code (GPU-Abnahme C1)
**Datum:** 2026-12-13
**Priorität:** P2. Kein Blocker, aber sichtbar auf jedem Spielerkamera-Bild.

## Befund
Quellen:
- `Tests/tools/capture_gpu_acceptance.gd`, Bilder `01` (Tag), `02` (Zielen, Nahansicht Rücken/Hände) und `05` (Nacht/Regen).
- Renderer: forward_plus-lavapipe. Das ist die CPU, aber derselbe Shader-Pfad wie auf einer GPU.
- Stand: Jason-Asset aus team-1 43a8ab9.

1. **Jacke:** Die Oberfläche wirkt wie Teppich oder Krokodilleder, mit starkem, grobem Rauschen über die ganze Jacke. Vermutung: Normal-Map-Stärke zu hoch oder falsche Kachelung. Eine Bomberjacke liest sich so nicht als Stoff.
2. **Haare:** Am Hinterkopf laufen deutliche parallele Streifen (Banding oder Moiré). Vermutung: Haarkarten-Alpha oder Anisotropie ohne Mipmaps / mit falschem Filter.
3. **Kragen:** Am Nacken sitzt ein schwarzer, rechteckiger Block zwischen Hals und Jacke. Er sieht aus wie fehlende Geometrie oder eine falsch zugewiesene Materialzone.

## Bitte
- Normal-Map-Stärke und Kachelung der Jacke prüfen; Ziel: Stoff, kein Teppich.
- Haarkarten mit Mipmaps und Alpha-to-Coverage oder Alpha-Hash prüfen.
- Kragen-Zone prüfen.
- Danach bitte ein Bild von `capture_gpu_acceptance.gd` Shot 02 in den Lane-Bericht legen.
