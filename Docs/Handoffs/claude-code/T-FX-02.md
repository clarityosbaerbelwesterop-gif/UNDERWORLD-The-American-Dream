# Handoff T-FX-02 – flipbook FX and per-shot visuals (C3)

**Branch:** `agents/claude-code` · commits fd41d92 (flipbooks, WIP), 04ec9ee (shot visuals), plus the final commit named in the journal · **Owner:** Claude Code (Scripts/fx/**, Scenes/FX/**, build_fx.gd, Assets/FX)

## What changed
| Area | Files | What it does |
|---|---|---|
| Sprite sheets | `Tools/underworld_pipeline/fx/build_fx_textures.py`, `Tools/uwp build-fx-textures`, `Assets/FX/Textures/T_FX_*.png` + `fx_textures.json` | 7 procedural flipbooks: muzzle 2x2 (2 stars, 2 side cones), smoke 8x8, fire 8x8 (seamless loop), explosion 8x8 (fire → smoke), spark streak, chips 4x4, blood 2x2. Seeded, deterministic, no third-party images. Manifest holds grid, blend, `r95` and `quad_scale` |
| Bullet holes | same generator: `T_FX_BulletHole_01/02` + `_N` | Black core, light spalled ring, radial cracks, dust halo; normal map from the height field |
| Particle shaders | `Scripts/fx/spatial_fx_particle{.gdshaderinc,_add,_mix}.gdshader` | Billboard with particle roll, flipbook with frame cross-fade, soft particles (depth fade), colour-ramp tint, HDR intensity for the glow, `axis_fade` (muzzle star fades when seen from the side) |
| FX scenes | `Scripts/tools/build_fx.gd` → `Scenes/FX/FX_*.tscn` (generated) | 22 textured layers replace the T-FX-01 gradient discs (only FX_Rain keeps its streaks). New `Cone` layer in FX_MuzzleFlash; no layer casts shadows |
| Shot visuals | `Scripts/fx/shot_fx.gd`, `fx_tracer.gd`, `fx_casing.gd`, `Scripts/combat/weapon.gd` | Bullet holes as Decals: max 32 per weapon, ride along on moving bodies, none on characters. Tracers: every 2nd rifle, 3rd SMG and every sniper round, at least 2 mrad wide at range. Casings out of `SOCKET_Eject` to the gun's right (TD-004 front +Z), bounced by ray, lying on the floor, at most 24, 6 s life; shotgun = red shell, revolver none |
| Import | `.gitignore` exception `!Assets/FX/Textures/*.png.import` | VRAM compression + mipmaps survive a fresh worktree; `_N` maps are imported as normal maps |

## Evidence
| Run | Result |
|---|---|
| `Tests/test_fx_textures.gd` | PASS, 269 checks (sheets: border, empty frames, fire loop, smoke growth, explosion fire→smoke, streak head, muzzle star/cone, hole core/ring/halo; scenes: shader, sheet, grid, flipbook/random frame, align/billboard, soft, HDR, no shadow, quad_scale, axis_fade, axis billboard for the side cone) |
| `UW_FX_SABOTAGE=notex` | FAIL (22): every layer drawn as a plain quad |
| `Tests/test_shot_fx.gd` (new) | PASS, 46 checks: holes (texture, orientation, position, size, cull mask, roll, metal tint, character, moving body, cap 32), tracers (cadence by class, < 1 m none, start at the muzzle, flight, direction, min width at 63 m, thin at the gun, free), casings (eject point, right + back + up, rest on the floor lying on its side, per class, revolver none, red shell, cap 24, gone after 6 s) |
| `UW_FX_SABOTAGE=shotfx` | FAIL (15) |
| Regressions found by the new tests and seen failing first | Casings flew out of the gun's LEFT (+X instead of front×up), test red at −0.86. The hole crater was darker than the wall (ring lum 0.40 < 0.6). The tracer was sub-pixel beyond 15 m (0.0008 rad). The muzzle star was a billboard from every side, 15 cm in front of the muzzle |
| test_weapon, test_fx, test_weapon_arsenal | PASS. test_weapon now checks that a body hit leaves NO hole: blood only. This is a behaviour change, not a looser test |
| `UW_FX_SABOTAGE=1` (test_fx) | FAIL (2) |
| Images | `Docs/Reports/renders_gpu/T-FX-02/` (forward_plus-lavapipe, CPU Vulkan, **no GPU**): `fx_library_fwdplus_lavapipe.jpg` (all 14 effects), `before_after_{1,2,3}_T-FX-01_vs_T-FX-02.jpg`, `shot_fx_fwdplus_lavapipe.jpg` (holes day and grazing, muzzle side and shoulder at night, tracer at night, casings in the air and on the floor) |
| Video | `shot_fx_fwdplus_lavapipe.mp4` (10 s, `Tests/tools/record_shot_fx.gd`, Movie Maker 30 fps): SMG burst over the shoulder, rifle bursts from the side, shotgun into a metal box, push-in on the holes. Watched frame by frame: flash per round, casings fly right and bounce, sparks on metal, holes accumulate |

**Full gate on a fresh worktree:** see the journal entry.

## Open, honest
- Look judged on lavapipe stills and one lavapipe video (frames checked one by one), never on a GPU and never by a second reviewer or a person. Bärbel or a GPU session must still watch it.
- Over the shoulder the muzzle flash is a fist-sized ball bigger than the SMG; tracers flying away from the camera are almost invisible (realistic, but little feedback).
- Glass, wood and blood impacts are still small; blood is a 2x2 sheet with no splatter decal on walls or floor.
- Daylight muzzle flash seen from the front is a white blob (additive over a bright sky plus the smoke puff).
- Bullet holes use one generic concrete look for every surface, only tinted for metal and wood; no glass cracks, no metal dents.
- Casings are plain cylinders with no neck or rim; no casing sound (audio would need someone to listen).
- Godot writes random `unique_id=` into regenerated `.tscn`, so build_fx output is not byte-identical between runs (the gate does not rerun it).
