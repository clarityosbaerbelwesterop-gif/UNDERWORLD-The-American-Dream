# T-UI-06 / T-LOOK-10 / T-PERF-08 – opening, title screen, sky, windows, shared textures · PARTIAL

## Opening and title (T-UI-06)
- `TitleIntro`: black, "ClarityCompassStudio presents" (name decided by the owner on 2026-12-25; one constant, `TitleIntro.STUDIO`, also used by both credits), title over the first city shot, menu. Once per start; any key, button or click skips it and presses nothing else. Holds the black up to 24 s while the city loads.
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

## Loading screen pictures (2026-12-25)
**What the player gets:** on the way into a city he sees one of seven painted pictures of it (four of Los Angeles, three of New York) behind the city name, the help line and a bar that fills.

**Causes, three of them**
1. The pictures were never made: `Assets/UI/Loading/` did not exist.
2. Even with pictures nothing would have shown. `loading_screen.gd` set only the anchors of new controls, and Godot then keeps their size, which is 0 x 0. The picture, the black and the dark foot were never drawn; the player saw the words over the frozen game. Fixed with `_fill()`.
3. The bar's anchor was set the same way, and on a fast load its goal ran past 1.0 (measured 4.8 times its length in the test). Fixed with `_grow()` and a limit.

**Pictures.** All: Forward Plus on lavapipe (software renderer, CPU), 1920x1080, then `loading_stills.py`. Marks 0 to 5, my own, no independent review.

| File | Renderer | Shows | Good | Weak | Mark |
|---|---|---|---|---|---|
| LA_1 | lavapipe | Jason at the red Muscle, evening | clear figure, light, depth | car is a simple model, roof line odd | 3.5 |
| LA_2 | lavapipe | FBI and police, cruiser with lights | blue light, story is clear | policeman stiff, arms off the body | 3 |
| LA_3 | lavapipe | Jason and Sam, morning, pickup | calm, they face each other | large empty sky, stiff hands | 3 |
| LA_4 | lavapipe | three Cuervos in front of the van | strongest group, guns held well | empty van behind plain glass | 3.5 |
| NY_1 | lavapipe | Jason and a taxi with its driver | reads as New York at once | nose of the taxi cut off, flat light | 3.5 |
| NY_3 | lavapipe | Jason and two Kings at the columns | colours, building | three men in a row with hanging arms, a lamp post between them | 2.5 |
| NY_4 | lavapipe | roofs with water tanks at dusk | no weak figures, good depth | plain boxes, much sky | 3 |

NY_2 (Hermandad at night) is **left out** after three tries: far headlamps shine through the rifle and the eyes glare. I would not show NY_3 in a trailer or store page.

**Capture tool:** people were placed at a fixed height of 0.25 m and hung in the air with their toes down. They now stand on the ground under them; pictures are framed from about the knees up.

**Proof:** `test_loading_screen` 13 of 13. Red before: 2 without the folder, 2 on the unfixed screen (size 0 x 0, bar 4.78). Sabotage: early 1, open 2, bare (new) 2 FAIL. Before and after of the real screen: `/tmp/claude-0/wtlogs/mkit/evidence/loading_before.jpg`, `loading_after.jpg` (not in the repo).

**Open:** not seen on a real graphics card; no independent review. "FBI" and "POLICE" are readable on LA_2 as on the game's own models. The figures carry the stiffness of the idle pose; better standing poses would lift every picture. After changes to figures or cars, take them again: capture, look, paint.
