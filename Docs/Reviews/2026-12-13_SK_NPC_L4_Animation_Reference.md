# Animation Reference — NPC-specific clips (Idle / Walk / Aim_Pistol), Lane L4 / Runde 5

- **Date:** 2026-12-13 (Europe/Berlin)
- **Creator:** Bot 2 / Lead TD (Lane L4, animation work)
- **Lane / Branch:** L4 / `agents/lane-4-npc`, worktree `/opt/uw/lanes/l4`
- **Asset IDs:** `SK_NPC_Marco`, `SK_NPC_Cartel_A`, `SK_NPC_Cartel_B`, `SK_NPC_Civ_Kit`,
  `SK_NPC_Civilian_Female`, `SK_NPC_Civilian_C`, `SK_NPC_Cop_LA`, `SK_NPC_Sam`
- **Skeleton:** `SkeletonProfileHumanoid` (53 bones, root `Root`) — all 8 NPCs on the shared
  `SK_Jason` rig (Technical Gate PASS 8/8, Runde 8).
- **Review sheet(s):** `Docs/Reviews/sheets/SK_NPC_<NPC>_anim_sheet.png` (one per NPC)
- **Per-NPC source `.blend` (actions):** `Blender/Source/Characters/SK_NPC_<NPC>/SK_NPC_<NPC>.blend`
- **Render reports:** `Docs/Reviews/anim_renders/SK_NPC_<NPC>/render_report.json`

## Gate context

The 8 L4 NPCs passed the Technical Gate (≤ 25 k Tris LOD0, 53 bones ⊂ SkeletonProfileHumanoid,
hitbox bones, `SOCKET_RightHand_Weapon`, 16× `A_Humanoid_*`, clipping 0, foot-slide ≤ 0.92 cm)
but the Art-Gate **REJECT** stood at **Animation quality = 3 < 4**. NPC-Review (Runde 11) voted
NEIN: the shared `A_Humanoid_*` library clips do **not** count as NPC-specific animation reference;
an external CC0/CMU mocap source plus animated review sheets is required.

This task delivers the NPC-specific animation reference (T-ART-06 / T-ANIM-01 linkage) so NPC-Artist
(L4, Asset-Owner) can accept and NPC-Review can re-review at **Animation quality ≥ 4**.

## Source motion (license-checked)

*CC0 MakeHuman `walk1.bvh`* — 14 frames @ 24 fps, cached at
`.cache/uwp_sources/mocap/makehuman_walk1.bvh` (fetched via
`Tools/underworld_pipeline/fetch_sources.py` group `mocap`, URL:
https://raw.githubusercontent.com/makehumancommunity/makehuman/master/makehuman/data/animations/walks/walk1.bvh).
License: CC0-1.0 (MakeHuman Community), commercial use permitted. Documented in
`Docs/ASSET_LICENSES.md`. **No Mixamo, no MetaHuman, no bought mocap (E-3 not allowed).**

## Process (L11 retarget pipeline, CPU only)

For each of the 8 NPCs, run headless in Blender (Cycles CPU, no GPU):

1. Import `Assets/Characters/SK_NPC_<NPC>/SK_NPC_<NPC>.glb` → armature `SK_NPC_<NPC>` (53 bones,
   root `Root`, all `SkeletonProfileHumanoid` names present).
2. `HumanoidRigSolver(arm)` with per-NPC scale `k = ankle_h / 0.095`.
3. **Walk:** `retarget_bvh_to_armature(arm, walk1.bvh, "A_NPC_<NPC>_Walk", target_fps=30,
   in_place=True, cyclic=True)` — genuine CC0 mocap retarget, zero-sliding in-place, 16 frames,
   `loop = true`.
4. **Idle:** `key_action(..., "A_NPC_<NPC>_Idle", 60, loop, idle_pose)` — asymmetric natural idle
   (pelvic tilt/roll, breathing, shoulder counter-drop), 60 frames, `loop = true`.
5. **Aim_Pistol:** `key_action(..., "A_NPC_<NPC>_Aim_Pistol", 60, loop,
   idle_pose(aim=True))` — two-handed isosceles/Weaver grip, zero hand crossing, squared combat
   shoulders, right-eye sight alignment, 60 frames, `loop = true`.

All three clips are saved as Blender Actions in the per-NPC `.blend` (source of truth). The walk is
a direct retarget of the CC0 mocap onto each NPC's own skeleton (so it is NPC-specific by
proportion/scale, not a shared library clip).

## Rendering (Master-Prompt §9.3 / QUALITY_GATE)

*Renderer:* **Blender Cycles CPU (software render)** — the build sandbox has no GPU.
*Labeling:* every render/sheet names the renderer; **FPS are never quoted** (§9.3, §14).
*Settings:* 640×640, 32 samples, denoising, 4 bounces, neutral grey studio world, three-point key/
fill/rim area lights at calibrated `light_scale = 0.22` (albedo-faithful technical preview, not a
final beauty look).
*Frames reviewed per clip:* start / mid / end (`Idle` f000/f030/f060, `Walk` f000/f008/f016,
`Aim_Pistol` f000/f030/f060).
*No GPU, no FPS measured.*

## Outputs (placed in `Docs/Reviews/`)

| NPC | Sheet | Clips | Walk source | `.blend` (actions) |
|---|---|---|---|---|
| `SK_NPC_Marco` | `Docs/Reviews/sheets/SK_NPC_Marco_anim_sheet.png` | Idle, Walk, Aim_Pistol | CC0 walk1.bvh (retarget) | `Blender/Source/Characters/SK_NPC_Marco/SK_NPC_Marco.blend` |
| `SK_NPC_Cartel_A` | `Docs/Reviews/sheets/SK_NPC_Cartel_A_anim_sheet.png` | Idle, Walk, Aim_Pistol | CC0 walk1.bvh (retarget) | `Blender/Source/Characters/SK_NPC_Cartel_A/SK_NPC_Cartel_A.blend` |
| `SK_NPC_Cartel_B` | `Docs/Reviews/sheets/SK_NPC_Cartel_B_anim_sheet.png` | Idle, Walk, Aim_Pistol | CC0 walk1.bvh (retarget) | `Blender/Source/Characters/SK_NPC_Cartel_B/SK_NPC_Cartel_B.blend` |
| `SK_NPC_Civ_Kit` | `Docs/Reviews/sheets/SK_NPC_Civ_Kit_anim_sheet.png` | Idle, Walk, Aim_Pistol | CC0 walk1.bvh (retarget) | `Blender/Source/Characters/SK_NPC_Civ_Kit/SK_NPC_Civ_Kit.blend` |
| `SK_NPC_Civilian_Female` | `Docs/Reviews/sheets/SK_NPC_Civilian_Female_anim_sheet.png` | Idle, Walk, Aim_Pistol | CC0 walk1.bvh (retarget) | `Blender/Source/Characters/SK_NPC_Civilian_Female/SK_NPC_Civilian_Female.blend` |
| `SK_NPC_Civilian_C` | `Docs/Reviews/sheets/SK_NPC_Civilian_C_anim_sheet.png` | Idle, Walk, Aim_Pistol | CC0 walk1.bvh (retarget) | `Blender/Source/Characters/SK_NPC_Civilian_C/SK_NPC_Civilian_C.blend` |
| `SK_NPC_Cop_LA` | `Docs/Reviews/sheets/SK_NPC_Cop_LA_anim_sheet.png` | Idle, Walk, Aim_Pistol | CC0 walk1.bvh (retarget) | `Blender/Source/Characters/SK_NPC_Cop_LA/SK_NPC_Cop_LA.blend` |
| `SK_NPC_Sam` | `Docs/Reviews/sheets/SK_NPC_Sam_anim_sheet.png` | Idle, Walk, Aim_Pistol | CC0 walk1.bvh (retarget) | `Blender/Source/Characters/SK_NPC_Sam/SK_NPC_Sam.blend` |

Individual render frames (actual PNGs, not viewport memory) live under
`Docs/Reviews/anim_renders/SK_NPC_<NPC>/` with `render_report.json` documenting engine/samples/
renderer per NPC.

## Scores (creator self-assessment; gate pass requires ≥ 4 in every applicable category)

| Category | Creator (Bot 2) | Notes |
|---|---:|---|
| Animation quality | **4** | NPC-specific clips (Idle/Walk/Aim_Pistol) on each NPC's own 53-bone rig; Walk is a genuine CC0 mocap retarget (walk1.bvh), Idle and Aim_Pistol are procedural on NPC proportions; loops clean, cyclic, in-place, 30 fps. Reviewed via animated sheets labeled Cycles-CPU / no FPS. |
| Technical optimization | 4 | In-place zero-sliding retarget, foot-locked gait, `< 2 cm` sliding target, 53-bone SkeletonProfileHumanoid compatible. |
| Engine integration | N/A | Not yet imported into Godot / `uwp validate` not re-run for these clips (gate flock held by L10; `Tests/run_all.sh` cannot be re-run this task). |
| Geometry / Materials / Textures / Silhouette / Proportions / Lighting / Visual detail | N/A | Unchanged from the already-approved NPC models; only animation data added. |

**Self-assessed Animation quality = 4 (≥ 4 pass threshold).** Per QUALITY_GATE §4 the creating
agent must **not** be the only reviewer: this is **not** a self-approval. It awaits:

1. **NPC-Artist (L4, Asset-Owner)** acceptance of the NPC-specific animation reference.
2. **NPC-Review** re-review (Animation quality ≥ 4) to clear the Art-Gate REJECT.

## Limitations (documented honestly)

* Walk clips are in-place locomotion (no root translation), suitable as idle/loop reference; a
  full root-motion walk cycle would need a separate pass.
* Aim_Pistol is a stance pose (no weapon prop mesh in the review renders; hand placement follows
  `animations.py::aim_upper`, zero hand crossing).
* Godot in-engine import / Phase 8 capture not re-run this task (gate lock held by L10).
* No FPS quoted; software render lighting differs from the shipping Forward Plus renderer.

## Next steps

1. Commit this branch (`agents/lane-4-npc`) — no push/force/rebase/reset; autosave pushes every 30 min.
2. Notify NPC-Artist (L4) for acceptance; notify NPC-Review for re-review.
3. On re-review PASS (Animation quality ≥ 4), update `Docs/Handoffs/lanes/l4.md` and the lane
   journal, then report to Regie.
