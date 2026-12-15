---
name: uw-report-german
description: How to report to the owner Bärbel Westerop - German, short, plain language, honest, with evidence and exact times (Europe/Berlin). Use for every status message, task report and acceptance report.
---
# Reports to the owner

**Language/tone:** German, short and clear, plain words, no marketing ("AAA", "perfekt", "fertig" without proof). She wants the game to run **autonomously**: report only results, real blockers and decisions that are hers. Times in Europe/Berlin with the label (MEZ). Never print secrets/tokens.
**Quick status (chat, ≤ 8 lines):** what works now (concrete, 1–3 points) · what does not / unverified (GPU, listening, human playtest) · what you need from her (only real decisions) · next step.
**Task report** `Docs/Reports/BERICHT_<TASK>.md` (German):
```
## Bericht <Datum Uhrzeit MEZ> – <Task-ID> <Kurztitel>
Status: FERTIG | TEILWEISE | BLOCKIERT   ·  Branch/Commit: agents/claude-code @ <sha>
### Ergebnis (1–5 Punkte)
### Beweise
- Gate: RUN_ALL: PASS, Checks <vorher> → <nachher>, frischer Worktree <sha>
- Sabotage-Tabelle: Modus | Exit | FAIL  (neue + alle alten)
- Assets: uwp export --profile gate PASS, Tris x/Budget, Review-Datei, Bilder (Pfad, Renderer, GPU, was man sieht)
### Akzeptanzkriterien  [x] / [ ] mit Beleg
### Nicht geprüft / Grenzen   (z. B. kein Hörtest, keine zweite GPU)
### Geänderte Dateien · Offene Punkte · Entscheidungen für Bärbel (mit Empfehlung)
### Nächster Schritt
```
**Rules:** numbers with source; list unverified things explicitly; bugs as symptom · cause · fix · the test that now catches it; images: always say which renderer; list what was *not* claimed. Proposed owner decisions go into a TD (PROPOSED) or `Docs/BLOCKERS.md` and are repeated once in the report, not decided by you.
