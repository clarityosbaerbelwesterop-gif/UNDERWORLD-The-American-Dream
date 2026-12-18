# Schritt 1b – Sichtung aller alten Branches und PRs (2026-12-13, Claude Code)

Stand: `git fetch --all`, Vergleich jedes Remote-Branches mit `origin/agents/team-1` @ 43a8ab9 (`git rev-list --count team-1..<branch>`).
Ziel: nichts doppelt bauen, Brauchbares übernehmen.

## Ergebnis in einem Satz
Alle `claude/…`-Branches außer T-PROP-02 sind bereits vollständig in `agents/team-1` enthalten. `main` ist es ebenfalls, inklusive der am 2026-12-12 gemergten PRs #68–#71.
Übernommen werden musste nur die ungepushte T-WPN-06-Arbeit. Zwei Arbeiten gehören laut Split L9 und gehen per REQ dorthin.

## Tabelle
| Branch / PR | Inhalt | In team-1? | Entscheidung |
|---|---|---|---|
| `claude/t-ow-01…05`, `t-ow-06…10`, `t-veh-04/05`, `t-wpn-03/04/05`, `t-terr-01`, `t-ui-02`, `t-aud-02`, `t-qa-04` (PRs #52–#71, gemergt) | offene Welt, Story CH1/CH2, Wetter, Tag/Nacht, Wasted/Busted, Fahrzeug-/Waffen-Hero, Optionen, Welt-Audio, Kollisions-Audit, Verkehr-Fix | ja (0 Commits fehlen) | nichts zu tun |
| `claude/sleepy-volta-d7qdkf` | alte Sitzung (T-VEH-03) | ja | nichts zu tun |
| lokal `claude/t-wpn-06-weapon-switching` (nie gepusht) | alle 10 Waffen spielbar, Inventar, Wechsel, Schrot, Nahkampf, Granate/Molotow | nein | **übernommen**: `--no-ff` in `agents/claude-code` (d978328); Konflikte weapon.gd (team-1-Sabotage `ucx` erhalten) + TASK_BOARD |
| `claude/t-prop-02-hero-bake` (35079ca, WIP) und lokal 3b44833 (fertig, Gate PASS) | Hero-Bake für 21 Straßen-Requisiten (+ in 35079ca T-BLDG-03 Laden/Garage) | nein | **gehört L9** (Hydrant, Tonnen, Bushaltestelle, `props/kit.py`, LA-Gebäude). Gesichert als `agents/claude-code-t-prop-02-archive` @ 3b44833; Übergabe `Docs/Handoffs/REQ_L9_PROP02_BLDG03.md` |
| PR #72 `arena/4e4066a9…` (11 Commits, Draft) | Fortsetzung von T-PROP-02 durch eine andere Sitzung: CI-Gates aller 21 Props, Gold-Bar-UV-Fix, Capture-Kontaktbögen | nein | parallele Variante zu 3b44833 → L9/Regie entscheiden (Hinweis im REQ). Nicht anfassen |
| PR #67 `agents/team-1 → main` | Integrations-PR des Teams | – | gehört Regie/Eigentümerin |
| `hermes/*`, `hermes-status` | autonome Läufe vom 29.11. | `hermes/run-1` ja (PR #51); `hermes-status` hat 16 reine Status-Commits | nichts Brauchbares offen |
| `bot1/*`, `bot2/dev`, `bot3/*`, `cursor/*`, `pipe/*`, `arena/17d…`, `arena/6ba…`, `arena/b37…` | November-Arbeit (Pistole, Gate, Save, Fahrzeuge, Pipeline) | ja | nichts zu tun |
| `agents/lane-*` (4, 5, 8, 9, 10, 11, 12, 13) | team-1-Lanes | teils | Revier team-1, nur lesen |

## Hinweise für die Regie
- **Unterbranches `agents/claude-code/<task>` sind in git nicht möglich**, solange `agents/claude-code` existiert (Ref-Konflikt Datei/Ordner, `cannot lock ref`).
  Claude Code nutzt deshalb `agents/claude-code-<task>`, zum Beispiel `agents/claude-code-t-prop-02-archive`. Vorschlag: Split-Dokument §5.1 entsprechend anpassen.
- T-LVL-03 (M01-Garage: Greybox-Innenwände des Level-Builders durch das GLB ersetzen, echte Flanken-Tür) stand auf meiner alten Liste. `Scenes/Levels/**` und `build_level_calloway.gd` gehören jetzt L9, deshalb steht der Punkt ebenfalls im REQ.
