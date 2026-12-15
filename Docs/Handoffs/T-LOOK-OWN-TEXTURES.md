# T-LOOK-OWN-TEXTURES - our own materials, our own look

**Status:** OPEN, written 2026-12-14 (Ops, branch `ops/look-pass`). **Priority:** P1 for the look, right after the P0 fixes (Jason LOD, gate).
**Owner decision (Baerbel, 2026-12-14):** "Es ist unser Game, die Texturen sollen von uns gut aussehen." -> every surface texture that ships must be **made by our own generators** (numpy / Blender / Cycles bake). CC0 scans (Poly Haven, ambientCG) may be used as *reference only* (look at them, measure them, never copy pixels or ship them).

**Kurzfassung (DE):** Das Spiel sieht flach aus, weil (1) die Wand-/Strassen-Texturen fremde Poly-Haven-Scans in nur 512 px sind und die Fassaden 2-15x zu dunkel eingefaerbt wurden, (2) Strasse und Gehweg ohne Grossflaechen-Variation, ohne Abnutzung/Schmutz gekachelt werden, (3) das Licht nur Sonne + Himmelsfarbe ist (keine echte GI), (4) es keine Kantenglaettung gibt und (5) die Fassaden Kisten mit aufgemalten Fenstern sind. Blender ist nicht das Problem. Dieser Auftrag baut eine eigene Material-Bibliothek (2K, PBR, mit Wear/Dirt/Decals) und verteilt die Arbeit auf L9, L12 und Claude Code.

---

## 1. Audit (what is true today, with paths)

Measured on `agents/team-1` @ f50eb80 and `origin/agents/claude-code` @ db9434a, 2026-12-14. Renderer for all our pictures: **Forward Plus on Mesa lavapipe (CPU Vulkan)** via `Tools/godot_phase8_capture.sh --renderer fwdplus` (`/tmp/lvp/lvp_icd.json`). It shows the look faithfully (same shaders, fog, tonemap) but is not a GPU: no FPS, and the box has no real GPU. **Nobody has seen the game on a real GPU yet** (C1 report says the same).

### 1.1 How materials are made now
| Item | Fact | Path |
|---|---|---|
| LA kit / props material library | ~60 entries in `MATERIALS`; ~35 are **Poly Haven CC0 scans** (`asphalt_02`, `concrete_pavement`, `plastered_wall`, `red_brick_03`, `white_plaster_02`, `clay_roof_tiles_02`, `metal_plate`, `rubber_tiles`, ...), tinted with one RGB multiplier | `Tools/underworld_pipeline/props/kit.py` (MATERIALS, `TEX_SIZE = 512`) |
| Old LA kit generator | same idea, 7 PH scans tiled to 512 | `Tools/underworld_pipeline/environment/build_la_kit.py` (`_ph_mat`, `tex_sz=512`) |
| Fetch of the scans | downloads 1k scans at build time | `Tools/underworld_pipeline/fetch_sources.py` (`POLYHAVEN_TEXTURES`) |
| Characters | PH micro-textures + Cycles skin detail bake | `Tools/underworld_pipeline/characters/pbr_textures.py` |
| Building grammar | real window reveals, string courses, awnings, fire escapes, but **flat quads for glass, no interior, no per-window variation** | `Tools/underworld_pipeline/props/buildings.py` |
| Decals (already ours, procedural) | 13 decals: cracks, drain, graffiti (fictional crews), grime, manhole, oil, puddle, tire marks, trash; albedo + normal + ORM, 512-1024 px | `Tools/underworld_pipeline/decals/build_decals.py`, `Assets/Decals/DC_*`, `GodotProject/Scenes/Decals/` |
| Hero bake (edge wear, AO, curvature, one atlas) | exists, used for weapons | `Tools/underworld_pipeline/bake/hero_bake.py` (T-WPN-03) |
| Material upgrade at load (clear coat, skin SSS, sheen, wetness) | exists | `GodotProject/Scripts/game/material_pass.gd` |
| Terrain splat (3 tiled sets, 1024 JPEG) | exists | `Assets/Environment/Terrain/Shared/T_Terrain_*`, `Scripts/game/terrain_splat.gdshader` |

**Resolution / maps:** road, sidewalk, walls = **512x512** (JPEG q85-88 for D and ORM, PNG for N), tiled every 2-3 m -> 170-256 px/m. At 1080p the road under the camera needs ~600 px/m, so it is blurred and visibly repeats (grid pattern in the street shots). Maps present: albedo (D), normal (N), ORM (AO/rough/metal packed). **All three maps exist, but they come from the scans, there is no height/curvature/wear layer, no macro variation, no per-material dirt.** `Config/asset_budgets.json`: hero 2048, default 1024.

**Albedo is wrong (measured by Claude Code, `Docs/Handoffs/REQ_L9_FACADE_ALBEDO.md`, only on `agents/claude-code` so far):** stucco/brick/limestone are 2-15x too dark in linear (stucco 0.07-0.09 instead of 0.35-0.60; limestone 0.03 instead of 0.4), so exposure is pushed up, the sidewalk burns out ("snow") and houses stay "black". Cause: tint is applied to a scan whose mean is ~0.45, not to a mean-1 texture.

### 1.2 Lighting / environment now
| Item | Fact | Path |
|---|---|---|
| Presets | 5 `Environment` .tres: AgX (tonemap_mode 4), SSAO on, SSIL on, glow on, aerial fog, grade LUT per chapter (`Grading`) | `Assets/Environments/ENV_LA_{GoldenHour,Midday,Night}.tres`, `ENV_NY_{Night,Overcast}.tres` |
| Sky | `ProceduralSkyMaterial` (gradient + sun disc), no clouds | same files |
| GI | **none**: sky ambient + SSAO/SSIL. SDFGI deliberately off (TD-024: it collapsed the measured fill; cost unmeasurable without GPU). No ReflectionProbe anywhere in the project | `Docs/TECHNICAL_DECISIONS.md` TD-024 |
| SSR / volumetric fog | SSR + vol. fog only in NY presets (on `agents/claude-code`); LA had none | |
| Sun | one DirectionalLight, hard shadow edge (no angular size) | `GodotProject/Scripts/game/sun_preset.gd` |
| Anti-aliasing | **none** (project had no MSAA/TAA/FXAA/aniso setting at all) | `GodotProject/project.godot` |
| Haze | already tuned by Claude Code (T-LOOK-04) | `agents/claude-code` fb69de7 |

### 1.3 Street scene density (LA, 16 cells, 3827 instances)
Palms 707, street lights 576, bushes 260, trash cans 220, power poles 208, hydrants 170, awnings 134, dumpsters 134, wall signs 128, ... So the prop *kit* and placement exist (30 LA prop types). What is missing in the picture: **ground-level mess** (measured: **0 decal nodes in all 16 open-world LA cells** - the 13 decals are only placed in the M01 level `build_level_calloway.gd`), parked cars, people, sidewalk furniture variety, cables, and any *vertical* detail on the facades.

### 1.4 Main causes, in order of impact (what makes us look unlike GTA)
1. **Material quality:** borrowed 512-px scans, wrong albedo, no wear/dirt/macro variation. (this job)
2. **Facade geometry/detail:** boxes with flat glass, no interiors, no depth, no signage variety, mirrored shop sign text (GPU report item 20). (L9)
3. **Ground decals/clutter** missing in the open world. (L9 placement + C12 budget)
4. **Lighting:** no GI, hard sun shadow, plain sky. (C12)
5. **No anti-aliasing** (fixed on branch, below).
6. **Renderer:** lavapipe is not the reason the picture is flat (same shaders as a GPU), only speed. A GPU will not change the look by itself. (C1)

---

## 2. Already existing work - reuse, do not rebuild
Checked: `origin/claude/*` (25 branches), `origin/bot1/claude-handoff`, `origin/agents/claude-code`, `agents/claude-code-t-prop-02-archive`.
| What | Where | Rule |
|---|---|---|
| Look-dev calibration, single look source, AgX + SSIL, grade LUTs, material pass | `agents/claude-code` (T-LOOK-01/02), partly already on team-1 | C12 owns; extend, do not redo |
| Wet streets, haze pass | T-LOOK-03/04, `agents/claude-code` | C12 |
| Decal library (13) + M01 decal layer | team-1 (`Tools/uwp build-decals`) | extend with the new decals in 3.4, same generator |
| Facade albedo measurement + fix recipe | `REQ_L9_FACADE_ALBEDO.md` on `agents/claude-code` (`git show origin/agents/claude-code:Docs/Handoffs/REQ_L9_FACADE_ALBEDO.md`) | L9 implements it **as part of phase P1 below**, no second REQ |
| Hero bake pipeline (curvature wear, AO, one atlas) | `Tools/underworld_pipeline/bake/hero_bake.py` | reuse for non-tiling hero pieces (car paint, trim sheets) |
| Terrain splat, London plane tree, vegetation | T-TERR-01, T-VEG-02 on `agents/claude-code` | C12 |
| `origin/claude/t-prop-02-hero-bake`, `t-terr-01-terrain-veg`, `bot1/claude-handoff` | old branches | contain no own-texture library; `t-prop-02` is superseded by `agents/claude-code-t-prop-02-archive`; nothing to take |

Nothing in any branch generates our own tileable ground/wall materials. That is the new part.

---

## 3. The job

### 3.1 Own material library: `uwp build-materials` (owner **L9**, new files only)
New module `Tools/underworld_pipeline/materials/build_materials.py` (+ `Tools/uwp build-materials [--only MAT_A,MAT_B]`), deterministic per id (seeded), numpy + Pillow like `build_decals.py` (no network, no scans). Output per material:
```
Assets/Materials/Own/MAT_<Id>/MAT_<Id>_albedo.png   sRGB, 2048x2048, seamless
Assets/Materials/Own/MAT_<Id>/MAT_<Id>_normal.png   tangent space, OpenGL (Godot), unit length, seamless
Assets/Materials/Own/MAT_<Id>/MAT_<Id>_orm.png      R=AO, G=roughness, B=metallic
Assets/Materials/Own/MAT_<Id>/MAT_<Id>_height.png   16-bit, kept for decals/parallax, not shipped to the player build if unused
Assets/Materials/Own/MAT_<Id>/MAT_<Id>.tres         StandardMaterial3D, uv1_scale = 1/tile_m, name M_<Id>
```
**How (seamless, no scans):** periodic noise (wrapped FBM / FFT-filtered noise), Voronoi on a torus (aggregate, cracked paint, stucco), brick/ashlar grammar with per-brick colour + mortar erosion, all generating a **height field first**; then derive: normal from height (Sobel, strength per material), AO from height (multi-scale blur difference), curvature (Laplacian) -> **edge wear** (lighter/rougher on edges), **cavity dirt** (darker/rougher in pits and mortar), and a low-frequency **macro mask** (large stains) multiplied into albedo/roughness. Non-tiling hero pieces (car paint, shop-front trim sheet, hero doors) use Blender procedural nodes + Cycles bake via `bake/hero_bake.py`.

**Calibrated albedo (linear mean, must pass the test, from PBR tables and REQ_L9_FACADE_ALBEDO):**
| Material id | tile_m | linear albedo mean | roughness mean | Notes |
|---|---|---|---|---|
| `MAT_Asphalt_Worn` | 4 | 0.07-0.11 | 0.82-0.92 | aggregate speckle, polished tyre lanes (rougher centre, smoother wheel tracks), tar crack veins, patch seams |
| `MAT_Asphalt_Patch` | 4 | 0.05-0.08 | 0.75-0.88 | darker repair squares/trenches (used by decals + as 2nd layer) |
| `MAT_Sidewalk_Slab` | 3 | 0.28-0.40 | 0.75-0.90 | 1.5 m slab grid, expansion joints, gum/stain blobs, edge chips |
| `MAT_Curb_Granite` | 2 | 0.20-0.30 | 0.6-0.8 | chipped top edge, tyre rub, yellow/red paint wear variant |
| `MAT_Stucco_Cream/Peach/Sand/Mint` | 3 | 0.35-0.60 | 0.85-0.95 | trowel relief, hairline cracks, water streaks, peeled patches showing plaster; one base + 4 palette variants |
| `MAT_Brick_Red` / `_NY` | 2 | 0.15-0.25 / 0.12-0.20 | 0.80-0.92 | per-brick colour jitter, mortar recess, efflorescence, soot |
| `MAT_Concrete_Wall` | 3 | 0.30-0.45 | 0.80-0.95 | form-tie holes, board marks, rust streaks |
| `MAT_Roof_Gravel`, `MAT_Roof_Tile` | 3 | 0.15-0.30 | 0.85-0.95 | |
| `MAT_Window_Frame`, `MAT_Window_Glass_Dirty` | 1 | frame 0.1-0.5 / glass dark | glass 0.05-0.25 with dirt mask | glass: dust gradient bottom-up, streaks, 3 roughness variants |
| `MAT_Metal_Painted` (+rust/galvanized variants) | 1 | per colour | 0.35-0.7 | chipped paint over primer over steel |
| `MAT_CarPaint_Base` (C5, see 4) | atlas | per colour | 0.25-0.45 | clear coat via MaterialPass, orange-peel normal, dust on lower body, tiny scratches |

**Budget:** these are *world* materials: allow **2048** (add `"world_material": 2048` to `Config/asset_budgets.json` `max_texture_size`, validator update by L9). Ship the 8 near-field ones (asphalt, sidewalk, curb, stucco, brick, concrete wall, window glass, painted metal) at 2K, the rest at 1K. Import as VRAM-compressed (BC7 albedo, BC5 normal), mipmaps on; added VRAM <= 150 MB total (C12 verifies on the GPU).

**Tests (L9 writes, gate-ready, with sabotage control like the rest of the repo):** `Tools/underworld_pipeline/tests/test_own_materials.py`
- resolution 2048 (or 1024 for the listed small ones), 3 maps + .tres exist
- mean linear albedo and roughness inside the table above
- **seamless**: mean absolute difference between opposite edges <= 2x the difference between two interior neighbouring rows
- **no repetition at 4x4 tile**: no autocorrelation peak > 0.6 at lags between 0.1 and 0.9 tile
- normals unit length (mean error < 0.02), flat-colour fraction < 5 %
- provenance: generator source only, no file in `Assets/Materials/Own` is referenced in `Docs/ASSET_LICENSES.md` as third party; `UW_MATERIAL_SABOTAGE=1` (dark albedo / non-seamless) must FAIL
Then switch `props/kit.py` `MATERIALS` entries from `("asphalt_02", tint,...)` to `("own:Asphalt_Worn", ...)`, rebuild the kit (`uwp catalog build`), keep the old scans out of the shipped assets, update `Docs/ASSET_LICENSES.md` / registry (the PH scans leave the shipped set).

### 3.2 Phases
| Phase | Content | Owner | Done when |
|---|---|---|---|
| **P0** (first, quick) | Implement the albedo fix from `REQ_L9_FACADE_ALBEDO.md` in `kit.py` (normalise scan to mean 1, tint = target sRGB albedo), rebuild kit, merge. Closes GPU item 4 immediately | L9 | stucco/brick/limestone linear means in the table; before/after capture |
| **P1** | `build-materials` with asphalt, sidewalk, curb, stucco x4, brick; tests; switch roads/sidewalks/ShopStucco/Apartment/LiquorStore | L9 | tests green, `capture_look_ab.gd` shows no tile grid on the road, sidewalk is no longer white, 512 -> 600+ px/m |
| **P2** | rest of the table + wear decals (3.4) + dirty glass + window variation (3.3) | L9, L12 (Jason), C5 (car paint) | gate green |
| **P3** | street clutter density (3.5), environment/post (4), GPU sign-off | L9 + C12 + C1 | Baerbel compares before/after on her screen |

### 3.3 Facades (L9, `props/buildings.py`)
Windows: real **frame + recessed dirty glass + optional interior card** (dark room with a curtain/blind/lamp sprite, 3-4 variants, ~30 % of windows "lit" at night via emissive atlas cell), sill + drip streak decal below. Per-floor and per-bay **colour/variant jitter** (seeded by building id) so a block is not one repeated box. Fix the mirrored sign text (`VEGA LIQUOR & DELI`, GPU item 20). Shop fronts: roll-up shutter, awning, neon/LED sign emissive atlas.

### 3.4 Wear / dirt / decals (L9 via the existing `build_decals.py`, **new decals only**)
Existing 13 stay. Add: `DC_LA_AsphaltPatch_01/02` (repair squares), `DC_LA_TarSeam_01` (long thin seam), `DC_LA_WaterStreak_01/02` (facade drips under sills), `DC_LA_PaintPeel_01`, `DC_LA_Gum_01` (sidewalk spots), `DC_LA_LeafLitter_01`, `DC_LA_CurbGrime_01` (dark gutter line along curb, tileable strip), `DC_LA_Stencil_01` (road arrows, bike lane, "SLOW", worn), `DC_LA_Sticker_01` (poles). All own-drawn, fictional names (as now). Placement rules in `Scripts/tools/build_world_la.gd` (L9): along every street segment per 100 m: >= 6 cracks/patches, 1 oil/tyre set per lane per intersection, curb grime on both curbs, 2 stains per facade, graffiti on 1 of 4 side walls/rolling doors, 3-5 leaf/trash decals. Decal budget: <= 64 live decals in view (Forward Plus cluster limit; C12 checks).

### 3.5 Street clutter density (L9 placement, C12 budget)
Target per 100 m of street (both sides), measured by a new `test_street_density` (counts instances in loaded cells): trash cans 3, hydrants 1, street signs/poles 4, parking meters 3, news boxes 1, dumpsters 1, bus stops 0.5, utility poles 2 with cable meshes between them (new simple `SM_LA_Cable_Span`, curved tube), 6 parked cars (needs C5 car variants; **reuse the existing traffic car models**, no new car), 2 benches/planters (new small props allowed), awnings on 60 % of shop fronts, storefront A-frame/sidewalk signs. Vegetation: street trees (T-VEG-02 plane tree for NY; palms already 707) plus hedges/bushes at building fronts. People/traffic density already handled by C6 (T-OW-11).

---

## 4. Ownership split (who does what, who must not)
| Who | Scope | Files they own for this job |
|---|---|---|
| **Team-1 L9** (LA kit, Doc-Writer) | 3.1 material library + switch of the kit, P0 albedo fix, 3.3 facades, 3.4 decals + placement, 3.5 props and density test | `Tools/underworld_pipeline/materials/**` (new), `props/kit.py`, `props/buildings.py`, `decals/build_decals.py`, `Assets/Materials/Own/**`, `Assets/Decals/**`, `Scripts/tools/build_world_la.gd`, `Config/asset_budgets.json` (world_material key) |
| **Team-1 L12** (Jason art) | Jason's cloth/skin/leather/denim/hair textures **own-made**: replace the Poly Haven micro-textures in `characters/pbr_textures.py` by generated weave / leather grain / denim twill / stipple patterns (small 512-1K tiles, same generator style), fix the "jacket like carpet" (`REQ_L12_JASON_SHADING.md`, already open: **this is that REQ, no second one**). Keep the Jason P0 LOD fix first | `characters/pbr_textures.py`, Jason materials |
| **Claude Code C12** (look/environment/terrain) | Everything in section 5 (environment, AA, SSR, GI evaluation, sky, post), a shared **macro-variation shader** (world-space low-frequency dirt/colour multiply for road, sidewalk, walls to kill the last visible repetition; optional, only if P1 shows tiling), decal budget, VRAM check; uses L9's materials, does not generate textures | `Assets/Environments/**`, `Scripts/game/{sun_preset,material_pass,grading}.gd`, `time_of_day.gd` |
| **Claude Code C5** (vehicles) | Car paint: `MAT_CarPaint_Base` through its own `vehicles/body_hero.py` (Cycles bake: orange peel, flake, dust gradient, scratches); 6 body colours; windows tint (done T-VEH-06) | vehicles generator + `VH_*` |
| **Claude Code C1** (GPU acceptance) | Look sign-off with captures **from a real GPU** (Baerbel's PC): before/after of the three cameras in `GodotProject/Tests/tools/capture_look_ab.gd` (street midday, street low, street golden, aerial) labelled `forward_plus / <GPU> / <driver>`, plus the `-- --uw-bench` FPS file. Lavapipe pictures stay labelled as such. Asks Baerbel for the GPU run once (needs her PC) | `Docs/Reports/renders_gpu/T-LOOK-OWN/` |
| **Regie** | merges L9/L12 (gate: `RUN_ALL`), merges `agents/claude-code` on READY-TO-MERGE, keeps this doc's status table below current | this doc |

Conflict rule: C12 never edits generator files, L9/L12 never edit `Assets/Environments` or the grade. Shared hot files: `kit.py` is L9's; C5 may add vehicle materials only through `REQ_L9_...`.

---

## 5. Environment settings (C12, evidence: this branch)
Done on branch `ops/look-pass` (config-only, tests green: `test_look`, `test_settings`, `test_time_of_day`, `test_weather`, `test_world`, `test_boot` PASS on lavapipe):
- `project.godot`: MSAA 2x (`anti_aliasing/quality/msaa_3d=1`) + TAA, anisotropic filtering 16x (ground textures at grazing angle), directional soft-shadow filter quality 3.
- `ENV_LA_GoldenHour.tres`, `ENV_LA_Midday.tres`: SSR on (glass, car paint, wet road; NY presets already had it).
- `sun_preset.gd`: `light_angular_distance = 0.45` for golden hour + midday (soft shadow edge, contact-hardening).
Honest result: these are subtle (mean pixel change ~2/255, see `/tmp/uw-shots/look_ab_*.png`): clean edges and slightly softer shadows. **They do not fix the flat look; the materials (section 3) do.**
To do by C12 (needs a GPU to judge, hence not done blind here):
1. **Quality hook:** SSR/TAA/MSAA must follow the quality setting in `ui/uw_settings.gd` (like `ssao_enabled`/`ssil_enabled` do; `ssr_enabled = q >= 2`, MSAA 0/1/2 per level). The branch does not touch that file (C9's).
2. **GI re-evaluation on the GPU:** SDFGI for exteriors (TD-024 said "re-evaluate on a GPU"), or cheaper: 2-3 `ReflectionProbe`s per city block + sky ambient; LightmapGI for interiors (garage). Decide with measured FPS from `--uw-bench`.
3. **Sky:** swap `ProceduralSkyMaterial` for `PhysicalSkyMaterial` (Rayleigh/Mie, own, no download) or a Sky shader with generated cloud layer (own noise); keep the TD-024 card targets (grey card sRGB 130-160, white <= 250) by re-running `capture_lookdev.gd`.
4. **Volumetric fog** light shafts at golden hour (low density 0.002-0.004, length 64) if the GPU budget allows; keep T-LOOK-04 visibility numbers.
5. Post: slight lens vignette + filmic grade per chapter exist (LUT); add subtle contact shadow/AO strength tuning after P1 materials land, not before (AO on wrong-albedo materials hides the problem).

---

## 6. Acceptance (measured, not "looks good")
- Albedo table in 3.1 holds on the exported kit (`test_own_materials.py` + `REQ_L9_FACADE_ALBEDO` numbers re-measured on a street capture: walls no longer 28-44 vs sidewalk 133-161; target walls 70-140, sidewalk 120-170 sRGB at midday).
- `capture_look_ab.gd` street cameras: no visible tile grid on the road (autocorrelation test on the road ROI), sidewalk shows joints/stains, facades show per-window variation.
- Street density test (3.5) green.
- Every shipped texture under `Assets/Materials/Own`, `Assets/Decals` is produced by a generator in `Tools/underworld_pipeline`; `Docs/ASSET_LICENSES.md` lists no third-party scan as shipped for ground/wall/prop surfaces.
- Real-GPU before/after (C1) reviewed by Baerbel. Until then every look claim says "lavapipe".

## 7. Status (Regie keeps this table; one line per update)
| Date | Item | State |
|---|---|---|
| 2026-12-14 | Spec written, config branch `ops/look-pass`, before/after (lavapipe) in `/tmp/uw-shots/look_before_*.png`, `look_after_*.png` | done |
| | P0 albedo fix (L9) | open |
| | P1 material library + tests (L9) | open |
| | L12 Jason textures own-made | open |
| | C12 section 5 items 1-5 | open |
| | C1 real-GPU sign-off | open (needs Baerbel's PC) |
