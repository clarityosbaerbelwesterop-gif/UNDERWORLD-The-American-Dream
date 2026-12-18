# Handoff T-LOOK-03 – wet streets without golden glitter (C12)

**Branch:** `agents/claude-code` · commit 9dd7b06 · **Owner:** Claude Code (C12 look: `material_pass.gd`, weather)

## Problem (GPU report bug #5, LA image 05)
At night in rain the wet asphalt sparkled as gold dust under the sodium lamps, and no lamp reflection could be seen. Cause, measured in `MaterialPass.wet()`:
- the wet film pushed roughness down to 0.08;
- the asphalt normal map stayed at full strength;
- `metallic_specular` was 0.7.

Every normal-map texel then caught its own tiny highlight. A real wet road shows long, connected reflections of each lamp, because the water fills the pores and flattens the surface.

## What changed
| File | Change |
|---|---|
| `GodotProject/Scripts/game/material_pass.gd` | `wet(mat, amount)` keeps the dry values in meta `uw_dry` (roughness, albedo, metallic_specular, normal_scale) and blends with `amount`. Roughness goes to `WET_ROUGHNESS` 0.18, or `WET_ROUGHNESS_MAPPED` 0.3 when the material has a roughness texture, because the map still adds its own variation. Albedo is darkened by 45 %. `metallic_specular` goes to at most 0.5. The normal map is flattened to `WET_NORMAL` = 30 % of its dry strength, because the water fills the pores. `amount` 0 restores every dry value exactly |
| `GodotProject/Tests/test_look.gd` | New checks: wet normal scale ≤ 40 % of dry; wet roughness not below 0.25 with a map, 0.15 without; `metallic_specular` ≤ 0.5; drying restores roughness, colour and normal scale |
| `GodotProject/Tests/tools/capture_wet_road.gd` (new) | Before/after capture: `M_World_Asphalt` and `M_World_Concrete` on a straight road at night with sodium lamps, dry then wet |

## Evidence
| Run | Result |
|---|---|
| `test_look.gd` with the new checks on the old code | **FAIL (3)**: seen red first |
| `test_look.gd` after the fix | PASS |
| `UW_LOOK_SABOTAGE=1` | FAIL (5) |
| `test_weather.gd` | PASS (rain still wets and dries the world) |
| Image | `Docs/Reports/renders_gpu/T-LOOK-03/wet_road_night_before_after.jpg` (forward_plus on lavapipe, CPU Vulkan, **no GPU**): left = old values with gold dust; right = new values with connected, streaky lamp reflections |
| In-game check | LA night/rain gameplay shot 05, before (pass 3) vs after (pass 4), same camera. Pixels more than 30 levels above a 3 px blur of their surroundings: road 3.9 % → 2.1 % (−45 %), sidewalk 2.0 % → 1.4 % (−29 %), road centre unchanged (markings dominate) |

## Open, honest
- **Only partly fixed in the game image:** gold dust is still visible on the road in the bottom-left of shot 05. Likely causes to check next: the road decal layer, the crosswalk decals, or screen-space reflection noise, none of which `wet()` touches yet.
- Judged on lavapipe only; on a real GPU, SSR and screen-space effects can behave differently.
- The reflections on the right are still streaky, not mirror-smooth. That fits wet asphalt, but puddles (flat, almost mirror) are still missing; they would be decals, a later C12 item.
- Rain streaks being hard to see (the rest of bug #5) is not touched here.
- No independent art review.
