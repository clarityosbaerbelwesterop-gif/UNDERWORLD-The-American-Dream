# T-UI-06 / T-LOOK-10 / T-PERF-08 – opening, title screen, sky, windows, shared textures · PARTIAL

## Opening and title (T-UI-06)
- `TitleIntro`: black, "ClarityCompassAI presents" (**PROPOSED**, owner decides), title over the first city shot, menu. Once per start; any key, button or click skips it and presses nothing else. Holds the black up to 24 s while the city loads.
- `TitleWorld`: three real LA cells, dusk light, Jason at the Muscle, four cars driving the lanes (`RoadDriver`), three slow shots. Runs in Forward+ from medium quality on; otherwise (and until it has loaded) the painted skyline stays. Freed when the menu goes.
- `TitleCredits`: new menu entry. Reads `Data/credits_characters.json` (CC-BY needs the names in the game) plus the engine's own licence texts.
- Icon and boot picture: `Tools/underworld_pipeline/ui/build_icon.py` → `Assets/UI/`. `project.godot` SHARED-EDIT.

## Sky (T-LOOK-10)
- `CitySky` + `city_sky.gdshader`: clouds and stars on a dome, added by `GradedWorld`, so both cities, all story levels and the title have it. Colours come from the current environment and sun, cover from the weather. The environment resources and measured light values are unchanged; `fog_sky_affect` 1.0 → 0.4 so the haze no longer paints the sky one colour.
- `city_window.gdshader`: office floors are lit per tenant (warm, neutral or cool lamps, more than half dark at night), with desks and ceiling lamps instead of white panels.

## Shared textures (T-PERF-08)
- `addons/uw_import/shared_textures.gd`: a picture that sits in several `.glb` files is stored once in `Assets/Shared/` (generated, git-ignored). 1,157 → 745 pictures, 805 → 582 MiB (budget 700). Street pieces keep their own files because saved meshes name them. A picture that was shared once stays shared, so a partial re-import cannot break links.

## Evidence
- `test_title` 24, sabotage deaf / nocredit / wall each FAIL. `test_city_sky` 12, sabotage empty / stuck FAIL. `test_texture_import` 10, sabotage `1` / `copies` FAIL.
- Pictures: `Tests/tools/capture_title.gd` with `UW_TITLE_FULL=1` and `capture_title_world.gd`, Forward+ on lavapipe (CPU).

## Open
- Not seen on a real graphics card; loading time of the title city on a normal disk unknown. No independent art review.
- Nobody has listened to the title music with the opening.
