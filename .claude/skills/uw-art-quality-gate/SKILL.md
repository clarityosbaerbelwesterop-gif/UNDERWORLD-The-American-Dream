---
name: uw-art-quality-gate
description: The binding UNDERWORLD art quality gate - reference first, 8 phases, independent review, 0-5 scoring (pass = 4+ everywhere), honest status words. Use before calling any asset, material, VFX or level art finished, and when reviewing.
---
# Art quality gate (full text: `Docs/QUALITY_GATE.md` – protected, read it once completely)

**Phases:** 0 reference board (named real-world references adapted to the one UNDERWORLD look; measurements in metres; CC0/CC-BY or own concept only) → 1 blockout → 2 high-quality modelling → 3 PBR materials → 4 lit multi-angle renders (Cycles) → 5 **independent review** against the references → 6 refine until it passes → 7 game-ready validation (`uwp export --profile gate` PASS) → 8 Godot integration under game light + game camera (you: on a real GPU, Forward Plus).
**Independent review:** the creator is never the only reviewer. As a single agent do a **separate pass with fresh context** (e.g. a subagent that sees only references + renders + the checklist) and say who reviewed. Template: `Docs/Reviews/TEMPLATE_ASSET_REVIEW.md` → `Docs/Reviews/YYYY-MM-DD_<asset>.md` + sheet from `uwp review-sheet`. The Regie/owner gives the final sign-off.
**Scores 0–5:** Silhouette, Proportions, Geometry, Materials, Textures, Lighting, Visual detail, Animation quality, Technical optimisation, Engine integration. **Pass = ≥ 4 in every applicable category; a single 3 fails.** Never adjust a score to force a pass.
**Checklists** by type (characters, vehicles, environment) are in `QUALITY_GATE.md` §5–§7. All earlier hero assets were REJECTed (scores 1–3) – the bar is a *named frame from a shipped game*, not "better than before". Cheap tells to hunt: helmet-like hair, waxy skin, tube clothing without seams/wrinkles, same face on different NPCs, flat untextured surfaces, pristine edges, white-blown pavement, square particles, floating/clipping parts, scale mismatch in the hand.
**Status words:** `BACKLOG → IN PROGRESS → READY FOR REVIEW → COMPLETED` (only Regie/owner), `BLOCKED` with `B-0xx`. Registry `WIP` → `PRODUCTION-READY` only after the passed gate. COMPLETED ≠ production-ready.
**Honesty:** say what you looked at (list the PNG paths), name the renderer on every image, never write AAA/fertig/production-ready without the evidence, flag "unverified on real GPU/by a human ear" explicitly.
