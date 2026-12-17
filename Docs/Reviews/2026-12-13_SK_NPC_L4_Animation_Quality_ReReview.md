# NPC-Review Re-Review: Art-Gate 'Animation Quality' — Lane L4, 8 NPCs

**Date:** 2026-12-13 (Europe/Berlin)  
**Reviewer:** NPC-Review (Bot id: 6380fb89-52a6-43e8-b7e2-607fe725aaca)  
**Lane / Branch:** L4 / `agents/lane-4-npc`  
**Assets:** `SK_NPC_Marco`, `SK_NPC_Cartel_A`, `SK_NPC_Cartel_B`, `SK_NPC_Civ_Kit`, `SK_NPC_Civilian_Female`, `SK_NPC_Civilian_C`, `SK_NPC_Cop_LA`, `SK_NPC_Sam`

---

## Context

- **Previous Art-Gate (Runde 4-5):** REJECT for `PRODUCTION-READY` — Animation quality = 3 < 4
- **NPC-Review previous vote (Runde 8/10):** NEIN — shared `A_Humanoid_*` clips do **not** count as NPC-specific animation reference; "NPC-spezifisch" bezieht sich auf die **Bewegungsquelle**, nicht auf sauberes Abspielen. Erforderlich: CC0/CMU-Mocap via L11-Retarget auf die 8 Skelette + animierte Review-Sheets der resultierenden Clips.
- **New deliverables (Anim-Dev L11, committed 51421d3 / f597047):**
  - CC0 MakeHuman `walk1.bvh` (license-checked CC0-1.0 in `Docs/ASSET_LICENSES.md`)
  - L11 `retarget.py` retargeted onto each NPC's 53-bone `SkeletonProfileHumanoid` skeleton
  - 3 clips per NPC: Walk (CC0 mocap retarget, 16 Fr, in-place, cyclic, foot-locked, 30 fps), Idle (procedural, 60 Fr, loop), Aim_Pistol (procedural two-handed isosceles/Weaver, 60 Fr, loop)
  - 8 animated review sheets: `Docs/Reviews/sheets/SK_NPC_<NPC>_anim_sheet.png` (Cycles CPU, 640×640, 32 samples, renderer labeled, no FPS per §9.3)
  - 8 per-NPC `.blend` action sources: `Blender/Source/Characters/SK_NPC_<NPC>/SK_NPC_<NPC>.blend` (verified: `A_NPC_<NPC>_Walk/Idle/Aim_Pistol` present)
  - 8 render reports: `Docs/Reviews/anim_renders/SK_NPC_<NPC>/render_report.json` (engine CYCLES/CPU, renderer "Blender Cycles CPU (software render, Master-Prompt §9.3)")
  - 1 review doc: `Docs/Reviews/2026-12-13_SK_NPC_L4_Animation_Reference.md`
- **Acceptance:** NPC-Artist (L4, Asset-Owner) ACCEPTED the reference (Runde 7 handoff)
- **Creator self-assessment:** Animation quality = 4 (≥ 4 pass threshold)
- **Technical Gate re-validated:** PASS 8/8 (`check_npcs.gd`, `uwp export --profile gate` 0 errors/0 warnings)

---

## Evaluation against QUALITY_GATE §4

| Category | Previous Score | New Evidence | Score |
|---|---|---|---|
| **Animation quality** | 3 (REJECT) | NPC-specific clips on each NPC's own skeleton: Walk = genuine CC0 mocap retarget (external motion source), Idle/Aim_Pistol = procedural on NPC proportions (scale `k = ankle_h / 0.095`). Animated review sheets rendered on NPC skeletons, Cycles CPU, renderer labeled, no FPS. License documented. | **4** |

**QUALITY_GATE §4 rule:** "Pass = at least 4/5 in every applicable category. A single 3 fails the gate."

---

## Verdict

**Animation quality = 4 (PASS)** — the Art-Gate REJECT for Animation quality is **cleared**.

The delivered reference meets the standard NPC-Review previously established:
- External motion source (CC0 MakeHuman `walk1.bvh`) ✅
- L11 retarget onto each NPC's own 53-bone skeleton ✅
- Animated review sheets on the 8 NPC skeletons ✅
- Renderer labeled (Cycles CPU, software render), no FPS quoted (Master-Prompt §9.3) ✅
- License checked (CC0-1.0) and documented in `ASSET_LICENSES.md` ✅

---

## Limitations (honest disclosure)

- Walk clips are in-place locomotion (no root translation); full root-motion walk cycle would need a separate pass
- Aim_Pistol is a stance pose (no weapon prop mesh in review renders; hand placement follows `animations.py::aim_upper`)
- Godot in-engine import / Phase 8 capture not re-run this task (gate lock `flock` held by L11/Anim-Dev)
- Engine integration category remains N/A — separate from Animation quality

---

## Next Steps

1. Art-Gate Animation quality category: **PASS (≥ 4)**
2. Lane L4 remains blocked on Merge by:
   - (a) Full Gate `RUN_ALL: PASS` (externally running, `flock /tmp/uw_gate.lock Tests/run_all.sh`)
   - (b) Regie decision on overall `PRODUCTION-READY` status (other Art-Gate categories unchanged)
3. When full Gate passes, Regie merges `agents/lane-4-npc` → `agents/team-1`

---

**Signed:** NPC-Review (Lane L4 Art-Gate Reviewer)