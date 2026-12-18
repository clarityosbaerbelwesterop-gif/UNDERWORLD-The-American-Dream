# Handoff T-UI-03 – the HUD scales with the window (C9, GPU-report bug 16)

**Branch:** `agents/claude-code` · final sha and gate line in the journal · **Owner:** Claude Code (C9: `GodotProject/Scripts/ui/**`)

## Why
GPU-report bug 16 (P2), seen in the acceptance drive video at 6–9 s.
- The project has no stretch mode. That setting belongs to the Regie, and `project.godot` was not touched.
- The HUD was laid out in fixed pixels, so at 960×540 it took twice its share of the picture.
- The world subtitle band (1120 px wide) ran across the ammo counter and the health bar.
- The test also found an overlap at every resolution: the combat HUD's health bar sat on the world HUD's minimap, 214×56 px at 1080p.

## What changed
| Area | File | What |
|---|---|---|
| Reference canvas | `Scripts/ui/hud_layout.gd` (new, `HudLayout`) | Every UI layer is laid out once on a 1920×1080 canvas and scaled onto the window by `s = min(w/1920, h/1080)`. It re-fits on `size_changed`. The canvas is never smaller than 1920×1080, so 21:9, 16:10, 4:3 and 5:4 get more room instead of a squeezed layout. If the Regie ever sets stretch mode `canvas_items`, the visible rect is already 1920×1080 and `s = 1`, so the UI is never scaled twice. The screen zones are named here once. |
| Combat HUD | `Scripts/ui/hud.gd` | Health is docked bottom-left at map width, under the minimap. Weapon name and ammo sit bottom-right above the area-name slot. The subtitle is in a bottom-centre stack. In the open world, subtitles go to the world HUD (`_world_hud()`), so two bands can never be on screen together. The crosshair is centred on the canvas, and its lines stay ≥ 1 screen px. The GPS marker converts `unproject_position()` window pixels to canvas units. |
| World HUD | `Scripts/ui/world_hud.gd` | The minimap sits above the health slot (`MAP_SIZE = HudLayout.MAP`). Cash, stars, timer and clock share one top-right stack; they overlapped by 2–4 px before. The objective line and the subtitle share one bottom-centre stack that grows upward, so a 4-line Large subtitle pushes the objective up instead of covering it. The area name is docked bottom-right. |
| Subtitle band | `Scripts/ui/uw_settings.gd` | `fit_subtitle()` makes the dark band hug its line (text + margins + outline), at most 1000 px wide; longer lines wrap. It re-fits after a size change. |
| Menus | `Scripts/ui/pause_menu.gd`, `Scripts/ui/main_menu.gd` | Both sit on the same reference canvas. The pause panel was a bare child of its CanvasLayer and is now under a `Root` control. |
| Test | `Tests/test_hud_scale.gd` (new) | See below. |
| Test | `Tests/test_hud.gd` | The GPS-marker check now compares in window pixels (`marker.get_global_transform_with_canvas()`), still within 2 px. Headless windows are 100×100, so the canvas scale there is 0.052, and the old check compared canvas units with window pixels (548 px off). The check is no looser. |
| Capture | `Tests/tools/capture_hud_scale.gd` (new) | Open-world street, same subtitle line as the acceptance video. One PNG per window size. |

## Evidence
`test_hud_scale.gd` runs both HUD layers and the pause menu inside a SubViewport, side by side as in `LA_World`. It sets the SubViewport to real window sizes and reads the screen rectangles of the controls, not the constants.
1. Scale is `min(w/1920, h/1080)`, and every canvas covers the window exactly.
2. Every read-out keeps its 1080p share of the screen at 960×540, 1280×720 and 3840×2160, within 0.2 %.
3. No two read-outs overlap at 16:9, 21:9, 16:10, 4:3 and 5:4. Every label holds long text, and the subtitle is at its Large size over 4 lines.
4. Every read-out lies inside the window.
5. The band hugs a short line, stops at 1000 px, and sits under the objective line.
6. Crosshair, GPS marker (0.0 px off) and pause panel are correct at half scale.
7. The combat HUD on its own (M01 story level, no world HUD) keeps the same rules.

| Run | Result |
|---|---|
| New code | **PASS, 53 checks** |
| Same test on the **old UI code** | **FAIL**. At 960×540 it reports exactly bug 16 (`health/subtitle_combat`, `ammo/subtitle_combat`) plus `health/minimap 214x56 px` at every size, and 2–4 px overlaps in the top-right stack. |
| `UW_HUD_SABOTAGE=scale` (no scaling, band never hugs) | **FAIL (21)** |
| `UW_HUD_SABOTAGE=layout` (minimap back on the health bar) | **FAIL (8)** |
| Existing `UW_HUD_SABOTAGE=1` (frozen ammo/objective, `test_hud`) | Unchanged |

**Existing suites re-run with the change** (main worktree, before the full gate):

| Suite | Result |
|---|---|
| `test_hud` | PASS, 43 checks |
| `UW_HUD_SABOTAGE=1` on `test_hud` | FAIL (3), the same 3 as designed |
| `test_settings` | PASS, 49 (zero-HUD count, pause panel centred, subtitles) |
| `test_boot` | PASS, 7 |
| `test_world_systems` | PASS, 17 |
| `test_story_world` | PASS, 31 |
| `test_respawn` | PASS, 16 |
| `test_mission` | PASS, 125 |
| `test_save` | PASS, 59 |
| `test_time_of_day` | PASS, 8 |

**Images** (Forward Plus / Vulkan / lavapipe (CPU), the shipping renderer, NOT GPU performance): `Docs/Reports/renders_gpu/T-UI-03/hud_960x540_fwdplus_lavapipe.jpg` (canvas scale 0.5) and `hud_1920x1080_fwdplus_lavapipe.jpg` (scale 1.0). Same layout at both sizes, nothing overlaps. These were taken before T-UI-04, so they still show the old grid minimap. Jason looks broken in them; that is the L12 LOD bug (`REQ_L12_JASON_LOD.md`), not the HUD.

The full gate result is in the journal entry (2026-12-14 12:15, `T-CC-GATE`). It is red only in `test_world_collision`, which comes from the L9 kit (`REQ_L9_KIT_COLLISION.md`).

## Honest limits
- **Measured, not seen on a GPU.** The captures are Forward Plus on lavapipe (CPU), so they show layout, not performance.
- **Small windows mean small text.** At 960×540 the HUD keeps its share, so its text is half size: the subtitle is 11 px at Small and 20 px at Large. This is what stretch mode `canvas_items` would also do. The subtitle-size setting is how a player enlarges it.
- The canvas fit covers my layers only: combat HUD, world HUD, pause menu and main menu. Any future UI layer must call `HudLayout.fit()` on its root, or the Regie sets stretch mode `canvas_items` project-wide. Both together are safe.
- Not reviewed by a person. The HUD look (font, colours) did not change.
