# Development Log

## 2026-12-11 · Arena Agent · T-PROP-02 – CI 48893176020, API images recovered
- Run on `96c1a92` **PASS** in 35m12s: all-21 production-resolution gates, export/boot, Forward Plus, four-angle captures, the annotation-limit preflight and artifact upload.
- Check-run annotations contain 8/8 contact-sheet chunks and 2/2 Gold Bar chunks (max 3,800 chars each). Both JPEGs were decoded byte-for-byte and verified: contact 384x693 (21,491 B), Gold Bar 504x350 (5,676 B). Artifact `ci-143` is uploaded but the sandbox blob download still ends with EOF.
- Thumbnail sanity inspection: 21 props are present and no obvious render/material failure; Gold Bar base and top label area are visible. This is not independent art approval and the full-resolution artifact was not reviewed. PR remains Draft/WIP.

## 2026-12-11 · Arena Agent · T-PROP-02 – review-capture API fallback hardening
- Fresh CI `48885478380` on `9f8e118` **PASS**: all 21 production-resolution release gates, Linux export/boot, 21 four-angle Cycles captures, contact-sheet generation and `ci-142` artifact upload succeeded. The sandbox could not download artifact `ci-142` (EOF).
- API diagnosis: runner persisted only contact chunks `01_OF_12` through `10_OF_12`; each notice was cut to 4096 chars, and the Gold Bar chunk was absent. Therefore no production image was visually approved.
- Follow-up budget-limits the API JPEGs, emits 3,800-char chunks with a maximum of 10 notices, and adds a capture-path preflight check. Synthetic smoke test: 9/10 notices; both images round-trip byte-for-byte. Fresh CI and visual review are still required; PR #72 remains Draft/WIP and no merge approval is claimed.

## 2026-12-11 · Arena Agent · T-PROP-02 – prop review-capture path
- Workflow inspection showed CI `48826330622`'s `ci-141` only contains the generic M01 Phase-8 capture (`capture_m01_review.gd`), not renders of the 21 baked props. Corrected the report/task status; no prop art review is claimed.
- Added an opt-in CI capture path in `run_tests.sh`: render all 21 production-resolution scratch `.blend` files from four Cycles angles, compose a labelled contact sheet, upload under ignored `ci_prop_shots/`, and expose the contact sheet + Gold Bar through Base64 check annotations for the sandbox's blocked artifact host.
- Local static checks and a synthetic 21-image contact-sheet/annotation-chunk smoke test pass. The dedicated capture path still needs a fresh CI run; no art approval or merge readiness claimed.

## 2026-12-11 · Arena Agent · T-PROP-02 – Produktionsauflösungssweep, CI 48826330622
- GitHub-CI auf `9b6c1c8` **PASS** in 45m25s: `Tests/run_all.sh`, Linux-Export/Boot, Forward-Plus-Review-Shots und Artifact-Upload erfolgreich. Der neue Pfad baut und gated alle 21 Hero-Props bei Produktionsauflösung (1024² Ausgabe, 2048² Supersampling/AO); alle 21 Bake-Records/Quellassets werden geprüft.
- Die UV-Overlap-Releasegrenze **35 % blieb unverändert**. Gold-Bar-Mapgröße und GLB-Flächenmaterialzuordnung werden zusätzlich geprüft; kein Schwellenwert wurde gelockert oder Gate umgangen.
- Artifact `ci-141` (ID `16550227424`) enthält die CI-Ausgaben/Captures, ist aber aus der Sandbox nicht abrufbar (EOF am Actions-Blob-Host); auch Logabruf endete mit EOF. Deshalb keine visuelle Abnahme behauptet.
- T-PROP-02 bleibt **IN PROGRESS / BLOCKED**, Draft-PR #72 bleibt offen: menschliche Sichtprüfung der Captures, unabhängige Kunstfreigabe und ggf. dauerhafte Übergabe der in Scratch erzeugten Produktionsassets stehen aus.

## 2026-12-11 · Arena Agent · T-PROP-02 – Hero-Bake auf 21 Props (WIP, blockiert; Draft-PR #72)
- Auf dem aktiven Branch `arena/4e4066a9-underworld-the-american-dream` die T-PROP-02-Änderungen am Bake-/UV-Pfad und Regressionstests übernommen. Draft-PR #72 ist offen, nicht merge-ready. Kein Binärasset erzeugt oder geändert; `T-BLDG-03` bleibt vollständig außerhalb dieses Tasks.
- Neu: UV-Overlap-Regression mit zwei deckungsgleichen Dreiecken auf verschiedenen bzw. identischen Materialien sowie negativer Sabotage-Lauf; Prop-Integration prüft fünf repräsentative Hero-Bakes (Gold Bar, Label, Emissive, Hydrant, Weste) und deren Gates/GLB-Materialzuordnung.
- Verifiziert: `git diff --check`, Bash-Syntax der Testskripte und Python-Bytecode-Kompilierung der geänderten Module PASS. `./Tests/run_all.sh` wurde gestartet, aber vom Preflight vor der Testausführung abgebrochen – Blender fehlt unter `/workspace/tools/blender/blender`, kein Python mit `numpy + scipy + soundfile`.
- Auslesen der alten WIP-Sidecars aus Commit `35079ca`: 20/21 `gate` PASS, `SM_Prop_GoldBar` FAIL mit `UV_OVERLAP` 99,8 % (Grenze 35 %). Das sind keine frischen Ergebnisse.
- CI `48811908233` auf `8d1661a` stellte Toolchain/LFS bereit und führte die Per-Material-Diagnose am echten Hero-Bake aus. Ursache: Base-Slot 0 hatte nur 0,26 % Überlappung; der Keep-Label-Slot 1 enthielt 12 Dreiecke (sechs `P.box`-Flächen), die dieselbe Atlas-UV-Fläche belegten (**100 %** Slot-Überlappung; gesamt 70,56 %). Damit ist das Gate-Problem identifiziert, der Build blieb erwartungsgemäß FAIL.
- Fix committed als `e932ad9`: Gold-Stempel bleibt als gebackene Gold-Backing-Box erhalten; nur eine obere Quad-Fläche nutzt den Keep-Label-Atlas. Der Test prüft den echten gebackenen `.blend` (Materialslots/Overlap, quadratische Bake-Maps, 4:1-Stempel- und Label-Texelverhältnis) sowie einen absichtlichen Slot-Merge als Negativkontrolle.
- CI `48815361621` auf `e932ad9`: kompletter `Tests/run_all.sh`-Merge-Gate **PASS**; damit bestanden auch der frische Gold-Bar-Build/Gate, der gebackene UV-/Aspect-Test, der Slot-Merge-Sabotage-Lauf, GLB-Checks, Linux-Export/Boot und die automatischen Forward-Plus-Review-Shots. Das Actions-Artefakt `ci-137` ließ sich wegen EOF am Blob-Host nicht laden; die Shots wurden daher nicht visuell abgenommen.
- CI `48818708218` auf `92f418b`: `Tests/run_all.sh` erneut **PASS**; der erweiterte Test baute alle 21 Hero-Props frisch im Fast-Modus und führte für alle 21 das Release-Gate aus. Alle weiteren Workflow-Schritte (Linux-Export/Boot, Forward-Plus-Shots) ebenfalls **PASS**. Fast-Modus testet Pfad/UVs bei 256² und 4 AO-Samples, ist kein Produktions-Bake-/finaler Auflösungs- oder Art-Review-Nachweis.
- Noch offen: Produktionsauflösung für den finalen Gold-Bar-/Prop-Build sowie menschliche Sichtprüfung der CI-Render. Der Download von `ci-137` scheiterte mit EOF am Blob-Host; `ci-139` ist gelistet, aber nicht geöffnet. Keine visuelle Abnahme behauptet.

## 2026-11-30 · Claude Code · T-VEH-04 vehicle hero pass (profile cars)
- `Tools/underworld_pipeline/vehicles/body_hero.py` + `profiles.py`: dense body, wheel wells, flush doors, light units / grille / plates / mirrors / strips / exhaust; validator findings fixed (loose roof verts, over-wide bevels, 14-material budget). Gate 5/5; vehicle tests PASS. Report `Docs/Reports/BERICHT_T-VEH-04.md`.
## 2026-12-01 · Claude Code · T-OW-09 Wasted / Busted
- `Scripts/world/respawn_system.gd` (created by WorldRoot), `NPCController.arrest_mode`, `WorldHUD.show_title/fade_to/set_hud_hidden`, minimap hospital + police icons. Test `test_respawn.gd` 16/16; capture `Tests/tools/capture_wasted.gd`.

## 2026-12-01 · Claude Code · T-OW-08 dialogue cameras
- `StoryMissions.start/end_dialogue_cam`, `WorldHUD.set_letterbox` (cinema mode hides combat + world HUD, keeps subtitles), `NPCController.face_toward`, `cam_on` in CH1/CH2 data. `test_story_world` 31/31; capture `Tests/tools/capture_dialogue.gd`.

## 2026-11-30 · Claude Code · T-OW-07 weather
- `Scripts/world/weather.gd`, `MaterialPass.wet()`, `TimeOfDay.weather_light/_fog`, builder system entry (world roots rebuilt), rain bark lines, capture adds a rainy night. Test `test_weather.gd` 6/6.

## 2026-11-30 · Claude Code · T-OW-06 day/night cycle
- `Scripts/world/time_of_day.gd` + WorldHUD clock + builder system entry (both world roots rebuilt; cells unchanged). Test `test_time_of_day.gd` 8/8; capture `Tests/tools/capture_daycycle.gd`.

## 2026-11-30 · Claude Code · T-OW-05 chapter 2 stations 10-16 (story complete as a chain)
- `CH2_World_NY.json` M10-M16 (DRAFT); `story_missions.gd`: `prop` sets, objective `notice` / `teleport` / `player_health` / `fx`, `game_end` + `game_finished`; late enemies spawn with the fight. `Tests/test_story_ny_finale.gd` (generic objective autopilot) 22/22.

## 2026-11-30 · Claude Code · T-OW-04 chapter 2 stations 7-9
- `CH2_World_NY.json` M07/M08/M09 (DRAFT); `story_missions.gd`: `ally` NPCs (AllyCompanion), objective `spawn` / `kill`, story enemies on wave 0 (MissionManager put waves 1/2 to sleep - M04's FBI were dormant). `test_world_ny.gd` 37/37; story tests assert awake enemies.

## 2026-11-30 · Claude Code · T-OW-03 Wings -> Brooklyn (chapter hand-over)
- `Scripts/vehicle/aircraft.gd` (arcade flight), M05 Wings in `CH1_World_LA.json` (+ `next_scene`), `WorldLayout.city` + NY zones, builder `UW_WORLD_CITY=NY` -> `Scenes/World/NY_World.tscn` + 16 cells + `Data/World/NY_Brooklyn.json`, taxi job in `SideJobManager`, `Data/Missions/CH2_World_NY.json` (M06), streamer cache + serial loading, MissionManager accepts the player's ride for areas. Tests `test_aircraft`, `test_world_ny`, `test_story_world` (28).

## 2026-11-30 · Claude Code · T-OW-02 chapter-1 story chain in the open world
- `Scripts/world/story_missions.gd` + `Data/Missions/CH1_World_LA.json` (DRAFT): Arrival, The Route, Dead Drop hand-over, The Raid on the existing MissionManager; `GameBoot.return_scene/return_flag`; MissionManager prefers group `mission_car` and delivers with the car the package is loaded in; WantedSystem `set_level` + last-known-position search; WorldHUD binds mission objectives/subtitles/target blip. Test `test_story_world.gd` 21/21.

## 2026-11-30 · Claude Code · T-OW-01 open world LA (M4 start) + Rockstar method research
- `Scripts/world/` (layout, root, streamer, traffic, pedestrians, wanted, side jobs, barks, terrain, building variants, street batches), `Scripts/ui/` (world HUD + minimap, pause menu, settings, main menu), builder `Scripts/tools/build_world_la.gd` -> `Scenes/World/LA_World.tscn` + 16 cells + `Data/World/LA_EastHollow.json`.
- Tests `test_world.gd` (20) + `test_world_systems.gd` (17), five sabotage controls; captures `Tests/tools/capture_world.gd`. TD-038 PROPOSED. Docs: `Docs/Reports/BERICHT_T-OW-01.md`, `Docs/Design/SIDE_JOBS_LA.md` (DRAFT), `Docs/Research/ROCKSTAR_PRODUCTION_METHOD.md`.
- Session setup: vetted skills re-installed in this container (arjun988/blender-skills @904f095, opengamehq/opengame @70cdbf4, markdown only, per `Docs/SKILLS_AND_TOOLS.md`); toolchain preflight needed `numpy scipy soundfile` for the system python (pip).
## 2026-11-30 · Claude Code · T-WPN-05 knife + grenade, flat polished steel
- `props/weapons.py` knife / grenade hero versions; `props/kit.py` `steel_bright` without the metal-plate scan. All weapons rebuilt + baked. Report `Docs/Reports/BERICHT_T-WPN-05.md`.

## 2026-11-30 · Claude Code · T-WPN-04 long guns re-modelled
- `props/weapons.py`: detail library (`_rail`, `_slotted_handguard`, `_flash_hider`, `_curved_mag`, `_pistol_grip`, `_red_dot`, `_knob`) and new `rifle`, `smg`, `shotgun`, `sniper`; `props/kit.py`: anodized, cerakote_fde/od, blued, parkerized, polymer_grip. Gate 4/4; weapon tests PASS. Report `Docs/Reports/BERICHT_T-WPN-04.md`.

## 2026-11-30 · Claude Code · T-WPN-03 part 2 (hero bake in the pipeline)
- `Tools/underworld_pipeline/bake/hero_bake.py` (pistol method for every generator: HP bevel copy, shared atlas, edge-wear bake, AO, one D/N/ORM material, 2048 -> 1024), `bake/product_render.py` (auto-framed Cycles review sheets); `build-weapons` bakes every weapon (`UWP_HERO_BAKE=0` off, `UWP_HERO_FAST=1` iteration). Gate 9/9. Long guns remain blockouts -> T-WPN-04.

## 2026-11-28 · Bot 1 · T-ART-05 review (PR #11 → Bot 1 conflict PR), owner decisions
- Independent art review `Docs/Reviews/2026-11-28_WPN_Pistol_01_v1_Bot1.md`: **REJECT (art gate not passed)**, registry stays WIP; merged as WIP because all technical gates are green. v1 is a clear step up from v0 (silhouette, proportions, serrations, stipple).
- Owner decisions (TD-036): optional `Barrel` bone as an additive weapon-rig contract change (weapon tests must stay green); export textures at 1024² (REQ default), keep 2048² sources in the .blend.
- For Bot 3 (P7): gameplay still uses `PT_Pistol.tscn`; `test_weapon.gd` expects `Magazine` as a direct child while the real glb has it under `WeaponRig` - needs a recursive node lookup before the swap.

## 2026-11-28 · Bot 2 · T-ART-05 (WPN_Pistol_01 v1 quality pass, PR #11)
- `weapons/pistol_hs.py`: grip rebuilt as superellipse loft from profiles measured on board tile R3 (20° rake, palm swell, beavertail; v0/WIP grip was 7 cm deep and broke in the boolean), slide 27 mm, serrations as real LP geometry, closed guard narrowed, mag well/magazine re-raked, LP barrel 28 segments. `baker.py`: grip unwrapped as one angle-based sheet (fixes stipple seam patches on the straps). `hs_materials.py`: subtler wear, darker polymer. `build_weapon.py`: segment easing on the unchanged clip keys. `render_review.py`: rig for black guns, top camera roll fixed, 15 views, `--clay`.
- Full 2048² bake (2 m 43 s) → 5,814 tris, GLB 5.38 MB; `uwp --profile gate` PASS; Godot import clean; `capture_pistol.gd` Phase 8 shots (compat only); `Tests/run_all.sh` RUN_ALL: PASS. Before/after + ref-compare sheets, self-scorecard `Docs/Reviews/2026-11-28_WPN_Pistol_01_v1.md` (3 in Animation + Engine integration). Registry stays WIP.

## 2026-11-28 · Bot 1 · review + merge of #42 / #43 / #44, T-QA-03
- Fresh-worktree gates (`git lfs pull`, `UWP_PYTHON=/workspace/tools/audio-venv/bin/python`, `UW_AUDIO_REQUIRE_FILES=1`): main 69d3197 1228 → #43 1269 → #42 (#45) 1273 → #44 (#46) 1332 → audio in LFS (#47) 1332. Sabotage re-run: audio 15 FAIL, save 25/9/2 FAIL.
- #43 Ogg files committed to LFS (#47); ci.yml left unchanged (push token has no `workflow` scope) - CI still re-renders before the gate (harmless).
- Re-encoding the audio changes the Ogg bytes (Vorbis serial) although samples are identical: only commit a re-render when sounds change.
- T-QA-03: `Tests/check_toolchain.sh` preflight (Pillow in Blender's Python, audio Python); root cause of the "flaky" build-props exit 5. Negative control `UW_TOOLCHAIN_SABOTAGE=1`.
- #11 (pistol, `bot2/dev`): not superseded on main; Bot 2 then delivered v1 -> reviewed and merged as WIP (entry above).

## 2026-11-28 · Bot 3 · T-SAVE-01 (checkpoint save/load) – READY FOR REVIEW
- `SaveGame` (`Scripts/game/save_game.gd`): JSON slot in `user://saves/`, UW_SAVE v1 + SHA-256 checksum, atomic write; rejects missing/corrupt/foreign files. TD-035 PROPOSED.
- `MissionManager`: `save_slot`, writes every checkpoint, deletes on pass, `resume_from_save()`; checkpoints carry the package state + dead gunmen (restart keeps both). Fixes soft lock B-M01-09 (death after pickup -> crate back on the bench, unusable).
- `GameBoot`: slot `autosave`, continue on boot, `--new-game` discards. `run_gameplay_tests.sh`: per-test `UW_SAVE_DIR`.
- `Tests/test_save.gd` 59 checks incl. a second Godot process; `UW_SAVE_SABOTAGE=1/2/3` -> 25/9/2 FAIL.

## 2026-11-28 · Bot 3 · T-SAVE-01 (claimed)
- Claimed T-SAVE-01 (master prompt §8 #13, P1): checkpoint save/load. Highest open gameplay/systems item with no claude/* or arena/* branch or PR (#42 = vehicles, #43 = audio). Work on `bot3/dev`.

## 2026-11-26 · Claude Code · T-AUD-01 (audio library + AudioDirector)
- `Tools/underworld_pipeline/audio/` + `Tools/uwp build-audio`: everything synthesised in numpy/scipy (no samples). 135 events, 323 variations, ~11 MB Ogg Vorbis 48 kHz -> `Assets/Audio/`, runtime table `GodotProject/Data/Content/audio.json` (derived from the registry only, so CI re-renders never touch it). Decoded-peak check per file (Vorbis overshoot on fire crackle was +3.7 dB), DC removal, seamless loops (crossfade + seam check in the test).
- `Scripts/audio/audio_director.gd` (autoload `Audio`): hooks existing signals via `node_added` (no gameplay script edited): weapon fire + distance tail + casing + timed reload steps, dry fire, FX scene -> sound (loops attached to the effect), ricochet, NPC flyby, body fall, footsteps by stride + surface group, jump/land, vehicle engine 3-layer RPM crossfade + skid + road roll + crash/doors/start/stop + siren API, mission UI + stingers, explore/combat score, ambience bed + random one-shots. Buses created at runtime, music side-chain ducked by Weapons, hard limiter, 40+16 voice pools with stealing.
- Ogg files are **not committed**: `*.ogg` is LFS-tracked and git-lfs is not installable here (LFS upload hosts unreachable) -> `.gitignore` + CI step renders them before the gate (`UW_AUDIO_REQUIRE_FILES=1`); `bootstrap_cloud.sh` installs scipy + soundfile. Catalogue +1 (`AUD_Library_Core`, 107 entries).
- Tests:
  - `tests/test_audio_pipeline.py` (run_tests.sh [10]) PASS.
  - `GodotProject/Tests/test_audio.gd` PASS in CI (run 45877227725, `RUN_ALL: PASS` + export/boot). The sabotage run (`UW_AUDIO_SABOTAGE=1`, run 45878953010) fails 15 checks, as it must.
- CI found three bugs, all fixed:
  - AudioServer playbacks alive at quit → "resources still in use at exit". Headless now never calls `play()`; voices are booked by duration.
  - The test created a director before the autoload had entered the tree.
  - Delayed lambdas captured nodes → "Lambda capture was freed". They now capture instance ids.
- New CI step "Failure digest": on failure, the key log lines become check annotations, because log and artifact hosts are unreachable from the sandbox.
- Report `Docs/Reports/BERICHT_T-AUD-01.md`.
## 2026-11-25 · Claude Code · T-WPN-03 part 1 (weapon hero pass: revolver + base fixes)
- `props/weapons.py`: `_spline`, `_plate`, `_fluted_cylinder`, new revolver; `rig_and_sockets`: bone parenting (+Y bones, roll 0), export at frame 0. `props/kit.py`: `gen:scroll` / `gen:scroll_grip` (procedural scrollwork, metallic map for the gold inlay), `steel_engraved`, `grip_engraved`, steel_bright / gunmetal without the diamond-plate normal.
- All 9 grammar weapons rebuilt, gate 9/9; test_combat_db / test_weapon / test_fx PASS. Report `Docs/Reports/BERICHT_T-WPN-03.md`.

## 2026-11-24 · Claude Code · T-VEG-01 (vegetation + scatter)
- `props/vegetation.py` + `uwp build-vegetation` (kit materials chaparral / oak_leaves / bark_oak), 3 assets gate PASS; catalogue +3 (109).
- `TerrainTile.scatter()`: MultiMesh per plant type from the tile's splat + height maps (no rock, max slope, preferred layer, bilinear ground height, seeded), points kept as `uw_points` meta (instance buffers read back as zeros under --headless). `test_vegetation.gd` (+ negative control). First test run found 32/169 plants up to 1 m off the slope (nearest-sample height) -> bilinear.
- Honest: ~1500 plants is too sparse for real chaparral; denser cover needs LOD/impostors in the MultiMesh; no alpha leaf cards yet (close-ups look blobby).

## 2026-11-24 · Claude Code · T-TERR-01 (terrain)
- `terrain/build_terrain.py` + `uwp build-terrain`; fetch group `terrain` (Poly Haven CC0: aerial_grass_rock, dry_ground_01, aerial_rocks_02, rocky_terrain_02, forest_ground_04); `Assets/Environment/Terrain/Shared/T_Terrain_*` (1k).
- `terrain_splat.gdshader`, `MaterialPass._terrain` (per-tile splat map), `TerrainTile.setup()` (HeightMapShape3D from the 16-bit height PNG), `generate.py` per-object `uw_lod_distances_m`, config: prefix `TR_`, budget `Environment/TR`.
- `test_terrain.gd` (+ negative control), `Tests/tools/capture_terrain.gd`. Report `Docs/Reports/BERICHT_T-TERR-01.md`.

## 2026-11-24 · Claude Code · T-VEH-03 (light aircraft + motorcycle)
- `vehicles/motorcycle.py` + `Config/Vehicles/VH_Motorcycle_01.json` (kind motorcycle): Body, Fork (origin on the steering head), Wheel_F/R, rider sockets; validator knows Fork, Wheel_F/R. Gate PASS; first capture showed the forks with the emissive headlight slot -> slot order fixed. Catalogue: all P5 vehicles WIP.
- `vehicles/aircraft.py` + `Config/Vehicles/VH_Plane_Small_01.json` (kind aircraft, fictional marking UW-HOLLOW); `build_vehicle.build_sedan_from_spec` dispatches; validator: `Propeller`, `Wheel_NG/ML/MR` are functional names, aircraft FRONT_AXIS = SOCKET_Prop at -Y (span > length is correct). Gate PASS, catalogue WIP (P5). Render `Docs/Reports/renders_veh03/`. Not done: flight model (P7), control-surface animation.

## 2026-11-24 · Claude Code · T-NY-01 (New York set, wave 1)
- `props/buildings.py`: brownstone, tenement, bodega, bank_ny, subway_entrance (+ `_lintels`, `_cornice` with brackets); kit materials brownstone / brick_ny / limestone, emissive lamp_globe_green; `keep_origin` -> `uw_below_grade_m`, validator allows exactly that depth.
- ny_overcast: soft key (0.55, 12 deg angular size), ambient 3.0, exposure 2.5 (card luma ~125). Catalogue +5 (106 entries). `Tests/tools/capture_ny_street.gd` (runtime NY block, overcast + wet night with practicals). Report `Docs/Reports/BERICHT_T-NY-01.md`.

## 2026-11-24 · Claude Code · T-DECAL-01 (decals + textured streets)
- `Tools/uwp build-decals` (13 decals, numpy/Pillow, Decal scenes + manifest); `build_decals_calloway.gd` -> `LA_CallowayAve_Decals.tscn` (137), instanced by the level (builder updated).
- Streets: textured overrides from the kit maps (`_tex_mat`), kit asphalt/concrete calibrated (`mean_srgb`), road + sidewalk rebuilt (gate PASS); `LevelAudit.effective_albedo`. Golden hour sun 12 -> 18 deg, ambient 2.6 -> 3.2 (street was in deep shade).
- `test_decals.gd` (+ negative control), catalog: DC_LA_Decals + both sit clips WIP (93 WIP / 8 PLANNED). Report `Docs/Reports/BERICHT_T-DECAL-01.md`.

## 2026-11-24 · Claude Code · T-LOOK-02 (graphics pass)
- AgX + SSIL in ENV_LA_* (exposure golden 0.58 -> 0.76, midday 0.74 -> 0.84; cards in target), new ENV_NY_Night (volumetric fog, SSR) / ENV_NY_Overcast; SunPreset presets ny_night / ny_overcast + CHAPTER map + graded_environment().
- `Grading` (17^3 LUT per chapter, pure grade()), `GradedWorld` on the M01 WorldEnvironment (2-line scene change; builder updated), `MaterialPass` in Vehicle._assemble + CharacterVisual.set_model, `set_wetness()`.
- `test_look.gd`; capture tools `capture_look_presets.gd`, `capture_lookdev.gd` (UW_LOOKDEV_CAMS=calibration, UW_LOOKDEV_GRADE=0). Report `Docs/Reports/BERICHT_T-LOOK-02.md`.

## 2026-11-24 · Claude Code · T-VEH-02 (interiors + see-through glass)
- `vehicles/interior.py` (TD-031): front seats + headrests, rear bench (clamped under the rear glass; none in pickup/van), dash + instrument hood, steering wheel (torus rim, hub, 3 spokes, column) placed through the driver's grips, centre console, floor pan; `check_fit()` per car (head / soles / wheel vs windscreen).
- Body loft without the belt-height lid over the cabin, double-sided paint, alpha glass. Sedan collision hull: hull faces only (was NON_MANIFOLD). Muscle profile: roof +4 cm, sills -6 cm, seat 6 cm back. `validate.py`: `Interior` is a functional part name. Budget vehicles 12 -> 14 materials.
- Sit contract: soles -0.30 -> -0.22 (feet poked through the floor of the low cars), wrists 0.38 -> 0.34 (wheel rim under the windscreen), passenger palms on top of the thighs.
- Gate 6/6 cars; tests: fleet interior + glass on every car, seated pose checks; renders `Docs/Reports/renders_veh_interior/` (Jason driving, Marco beside him, visible through the glass).

## 2026-11-24 · Claude Code · T-ANIM-02 (B-011 seated poses)
- `animations.py` `sit_pose()`: 2 looping clips in the shared library (23 clips now). Contract: root = `SOCKET_Seat_*` (H-point), pelvis +3 cm, seat back 21 deg, head top 0.83 m above the seat, driver hands at 9-and-3 (wheel 0.36 m ahead / 0.38 m up), passenger hands on the thighs; arm reach 86-87 %, no IK clamp.
- `CharacterVisual.set_seated(slot, seat)` (tree paused, sit clip on the AnimationPlayer, visual pinned to the socket), `bone_global_position()`; Jason borrows `A_Jason_Sit_*` from `A_Humanoid_Sit_*`. `Vehicle`: driver seated while DRIVING, hidden during ENTERING/EXITING (enter/exit clips not door-aligned yet). `AllyCompanion`: Marco seated + rifle stowed.
- Tests: pelvis on the seat (0.03 / 0.04 m), head top under the roof, hands forward, left elbow inside the door (first capture showed it through the door: pole fixed), standing again after exit. Capture `Tests/tools/capture_seated.gd`.
- Honest: the sedan's glass is opaque and the car has no interior yet, so the occupants are not visible from outside -> T-VEH-02 (interior kit + tinted glass).

## 2026-11-24 · Claude Code · T-QA-02 (CI robustness)
- `.github/workflows/ci.yml`: the apt step stalled 20+ min twice (mirror); now `timeout-minutes: 15`, `timeout` on update/install, 3 attempts.

## 2026-11-24 · Claude Code · T-LVL-02 (M01 dressed with the kit; B-007 resolved)
- `build_level_calloway.gd`: west block = kit liquor store / office tower / stucco shop / Apartment4F (greybox only as fallback), kit traffic light + street sign, 14 street-furniture pieces out of the walking line, parked cars drawn as real P5 cars over the unchanged cover boxes (`VisualOnly` strips the car hulls at load).
- B-007: roof gunman = post at the roof edge; autopilot requires a clear shot line from gun height. M01 by input: seeds 1/2/3/4/5 PASS (190-200 s; seed 2: 47 shots instead of 82).

## 2026-11-24 · Claude Code · T-FX-01 (P6: effect library)
- `Tools/uwp build-fx` -> 14 `Scenes/FX/FX_*.tscn` (GPU particles, procedural textures, light flashes), `FXEffect` (spawn, self-free, impact choice by surface). `weapon.gd`: muzzle flash per shot, surface impact per hit. TD-030 PROPOSED.
- `test_fx.gd` (scene contract, lifetimes, catalogue, real shots: wall -> concrete, car -> metal, NPC -> blood; negative `UW_FX_SABOTAGE=1`). Capture tool: `--fixed-fps` + warm-up (60 ms flashes on a CPU renderer). Found: PROCESS_MODE_DISABLED removes hitboxes from physics.

## 2026-11-24 · Claude Code · T-CHAR-01 part 2 (13 figures)
- MakeHuman/MPFB2 CC0 sources reachable after the owner-approved environment change (files2.makehumancommunity.org, github.com); slow server (25 KB/s per connection) -> parallel ranged download, zip-verified.
- 13 figures built with `uwp build-character` + exported (dev 13/13; bosses needed a `Characters/SK_Boss` budget (30k) and Sam-level muscle against jacket clipping). Bosses: concealed heavy vest, no helmet (combat.json `armor_concealed`; test). Blue-jeans calibration (light denim set). Line-ups per faction in engine.

## 2026-11-24 · Claude Code · T-VEH-01 (P5: vehicle body profiles + 5 cars)
- `Tools/uwp build-vehicles` (`vehicles/profiles.py`): police cruiser, NY taxi, muscle coupe, crew-cab pickup, delivery van (3.3–3.7k tris), clean hull-only UCX (gate PASS 5/5; the sedan's hull still fails the gate), invented liveries. TD-029 PROPOSED.
- `test_vehicle_fleet.gd`: each car assembles in vehicle.gd, parks (±2 mm), drives (7.7 m/s after 2 s); negative `UW_VEH_SABOTAGE=radius`. vehicle.gd: rear doors optional. Motorcycle + plane stay PLANNED (P7 mechanics).

## 2026-11-24 · Claude Code · T-CHAR-01 part 1 (NPC visuals)
- **Bug fixed:** every NPC in M01 rendered as its PT capsule over the real model. CharacterVisual hid only its own PT_ children, while NPC scenes keep PT_Capsule/PT_FrontMarker as siblings. Test + negative control `UW_ANIM_SABOTAGE=capsule`.
- `CombatDB.apply()` attaches the archetype's armor props to the skeleton (vest on Chest, helmet on Head, pickup collision stripped); test. `Tests/tools/capture_archetypes.gd` renders the tier line-up per faction. 13 faction/boss character specs in `Config/Characters/` (built in part 2).

## 2026-11-23 · Claude Code · T-WPN-01 (P5: weapon grammar + 9 weapons)
- `Tools/uwp build-weapons` (`props/weapons.py`; kit gains multi-part assets): revolver, SMG, pump shotgun, carbine, bolt-action sniper, knife, bat, grenade, molotov. Parts Frame/Slide/Magazine/Barrel/Trigger/Hammer, sockets Grip/Muzzle/Eject, rigid rig with Fire/Reload/Empty. Reload length read from combat.json. 152–932 tris. TD-028 PROPOSED.
- `combat.json` `scene` links + `CombatDB.weapon()` loads them; `test_combat_db.gd` checks muzzle in front, Magazine node, 15 clips, Reload clip == reload_time (with a self-check that +0.5 s fails). uwp test [9] builds rifle + revolver through the gate. Capture: weapons in side profile, objects lifted onto the ground.

## 2026-11-23 · Claude Code · T-BLDG-01 (P3: building grammar + 8 LA buildings)
- `Tools/uwp build-buildings` (`props/buildings.py`, kit `wall()` with real openings): apartment 4F (fire escape, water tank), motel (gallery, 16 rooms, pole sign), gas station (kiosk, canopy, pumps, price sign), warehouse M01 (dock, 3 roll-up doors), hangar (barrel vault), office tower (8 floors, curtain-glass ribbons, penthouse), Crestmont villa (hip roof, balcony, garage), liquor store (security bars, awning, mural). 492–3,864 tris, ≤ 8 materials each. TD-027 PROPOSED.
- Verified: `uwp --profile gate` 8/8 PASS; Godot import 0 errors/warnings; catalogue import test; uwp tool test builds liquor store + hangar from a synthetic cache through the gate; Forward Plus captures `Docs/Reports/renders_buildings/`.

## 2026-11-23 · Claude Code · T-PROP-01 (P2/P3/P5: prop generator + 27 assets)
- `Tools/uwp build-props` (`Tools/underworld_pipeline/props/`): primitives (bevelled box, cylinder, lathe, swept tube with parallel-transport frames, arc shells, labels), CC0 material library (17 Poly Haven sets), world-space UV0 + lightmap UV1, label atlas per asset, authored UCX collision. TD-026 PROPOSED.
- 27 assets built and exported with `uwp --profile gate` (all PASS): road intersection + crosswalk tiles, traffic light, hydrant, trash can, bus stop, chain-link fence, dumpster, payphone, newspaper box, parking meter, street sign, billboard, bush, power pole; cash bundle, phone, gold bar, contraband brick, duffel, barrel, pallet, toolbox, workbench; light vest, plate carrier, tactical helmet. Catalogue: 44 WIP / 57 PLANNED.
- Verified: Godot import 0 errors/warnings; `test_assets.gd` catalogue check (collision, LOD ranges, textured surfaces) PASS, negative `UW_ASSET_SABOTAGE=nocollision` → FAIL; uwp tool test [9] (synthetic texture cache → build → gate; no cache → loud failure); Forward Plus captures `Docs/Reports/renders_props/`.

## 2026-11-23 · Claude Code · T-DATA-01 (P1: combat database + content catalogue)
- `Docs/PRODUCTION_PLAN.md`: 10 content-first milestones P1–P10 to the finished game, studio tool → our equivalent mapping, owner decisions E-3/E-4/E-5/E-8.
- `GodotProject/Data/Content/combat.json` + `CombatDB`: 10 weapons (pistol, revolver, SMG, shotgun, rifle, sniper, knife, bat, grenade, molotov) with armor penetration; armor (light/heavy vest, helmet); 8 archetypes incl. boss with 2 phases; 7 factions with rosters. Armor in `DamageReceiver` (zone, absorb, penetration, depletion, reset). TD-025 PROPOSED.
- `Config/Content/catalog.json` (101 entries: 17 WIP, 84 PLANNED) + `Tools/uwp catalog check|status|plan|build` (plain Python). Verified: `test_combat_db.gd` 33 PASS (TTK pistol body hits: civilian 3, light 4, medium 6, heavy 11, boss 31), negative `UW_COMBAT_SABOTAGE=1` → 8 FAIL; uwp catalogue tests 13 PASS incl. sabotaged catalogue and stray .glb.

## 2026-11-23 · Claude Code · T-PIPE-06 / T-PIPE-05 (pipeline audit, release gate)
- Audit `Docs/Reports/AUDIT_T-PIPE-06_Pipeline.md` (15 findings). New **release gate** `uwp export --profile gate`: strict + LODs (>= lod_min_triangles) + collision required + TD-012 LOD/collision budgets + zero clothing clipping. Run over all 17 sources: 8 pass technically (kit, crate, pistol), all 7 characters + sedan fail (clipping 1-4 verts hidden by the dev rule, teeth UV 32.5 %, Cop origin, no character LODs, non-manifold sedan hull).
- Fixes: convex hull really <= 64 verts (was 65); functional part names (Wheel_FL, Door_FL, Slide ...) no longer naming errors. TD-012 values in `Config/asset_budgets.json`. TD-021 hybrid pipeline PROPOSED; playthrough TD renumbered TD-021 -> TD-023 (master prompt reserves TD-021).

## 2026-11-23 · Claude Code · T-QA-01 (CI)
- `.github/workflows/ci.yml`: every PR + push to main runs `Tools/sandbox/bootstrap_cloud.sh` (Blender 5.2.4 bpy, Godot 4.7.2, templates; cached), `Tests/run_all.sh`, `Tools/build/build_linux.sh` and Forward Plus review shots on Mesa lavapipe; logs + shots as artifact. LFS objects come from the Actions cache keyed by the pointer list (B-005 bandwidth). Manual `workflow_dispatch` input `sabotage` (validated `UW_<AREA>_SABOTAGE=<v>`) = negative control.
- `Tests/run_all.sh` now fails if the run modified tracked files (the smoke export rewrote `Assets/Test/PT_PipelineTest_Crate.*` on every run with a newer Blender). Crate re-exported with Blender 5.2.4 (byte-identical on re-run).

## 2026-11-23 · Claude Code · T-BUILD-02 (M01 acceptance, input-only)
- **New gate:** `Tests/test_playthrough.gd` + `Tests/tools/m01_autopilot.gd` play M01 through the shipping entry scene with input actions only (TD-023 PROPOSED, deterministic seed 2, QA cheat invulnerable stated). Result: MISSION COMPLETED in 221.9 s game time, 23 hits.
- **20 blockers found and fixed** (pipeline: COLLISION_MICRO_LIP rule, trimesh from LOD0; level: kerb lines, garage rotated 180°, wave spawns per layout §5, 6 cover anchors, rooftop spawn; mission: interact input, package load, outro, revive, restart placement, carried-item collision, stale area overlap, enemy reset; AI: wave briefing, NPC step-up, ambush pressure; HUD: subtitles never cleared, duplicated HUD widgets). Details + tests: `Docs/Reports/BERICHT_T-BUILD-02.md`.
- **Balance** measured, not changed: TD-022 PROPOSED difficulty layer (value 1.0), B-007/B-008 OPEN.
- Forward Plus video (Movie Maker, lavapipe): `Docs/Reports/renders_fwdplus_m01/`.

## 2026-11-23 · Claude Code · T-ENV-01 (cloud toolchain)
- **Toolchain:** `Tools/sandbox/bootstrap_cloud.sh` installs the exact studio versions without apt: Blender **5.2.4 LTS** as `bpy` wheel + CLI shim, Godot **4.7.2** official (SHA512), Linux/Windows export templates; links `/workspace/tools/*` so all repo defaults work.
- **Forward Plus without GPU:** Mesa lavapipe (Vulkan on CPU) runs the shipping renderer under Xvfb; `Tools/godot_phase8_capture.sh --renderer auto|fwdplus|compat` (+ `--movie` for Godot Movie Maker). Exported release binary recorded 240 frames of M01 in Forward Plus (15 % real time).
- **Fix:** `run_tests.sh` numpy-interpreter lookup now accepts a bpy-wheel shim's venv (was FAIL "no python with numpy found").
- **Gate:** `RUN_ALL: PASS` 749 checks; `build_linux.sh` exit 0; `UW_BUILD_SABOTAGE=1` exit 6.

## 2026-11-23 · Bot 1 · Review of PR #17 (Auftrag 02) + fixes
- **Verified** merge `d3809d0` on a fresh worktree (`git worktree add`, `git lfs pull`, `Tests/run_all.sh`): `RUN_ALL: PASS`, 738 checks (smoke 12, uwp 58, import 71, AI 102, HUD 40, level 23, mission 105, player 171, vehicle 88, weapon 68) – matches the report. Test diff 1c619b2..d3809d0: no test removed or loosened; hitbox count 5 → 7 follows the new bone zones; vehicle enter/exit waits use the clip-driven `enter_duration()/exit_duration()` (fallback = old data times). `Config/`, `Tests/*.sh`, `QUALITY_GATE.md` unchanged. LFS: 114/114 pointer files, `git lfs fsck --pointers` OK.
- **Defect – build boots the wrong scene:** `run/main_scene` was `Scenes/Main.tscn` (pipeline smoke scene with the PT crate) and no code outside the tests called `MissionManager.start()`. Fix: `Scenes/Game_M01.tscn` + `Scripts/game/game_boot.gd` (TD-020), `Tests/test_boot.gd` 7 checks, `UW_BOOT_SABOTAGE=1` → 2 FAIL; `build_linux.sh` requires the `UNDERWORLD: GameBoot` banner (exit 8).
- **Defect – Marco through the roof:** Phase 8 capture showed the standing Marco pose poking through the sedan roof (no sit clip). Fix: pose hidden while seated, shown on unboard (`ally_companion.gd`), `test_mission.gd` +4 checks.
- **Defect – flaky `test_level`:** navmesh path 0 points in 1 of 3 fresh runs (async navigation map sync). Fix: bounded wait (≤ 240 physics frames) until the map iterated with the region; 6/6 green afterwards. No check loosened.
- **Hardening:** all `UW_*_SABOTAGE` switches only in debug builds (`OS.is_debug_build()`).
- **Linux export:** official 4.7.2 Linux templates (only `linux_release/debug.x86_64`, range-extracted from the .tpz) → `build_linux.sh` exit 0, 71 MB + 95 MB PCK, smoke clean; `UW_BUILD_SABOTAGE=1` → exit 6. Release binary under Xvfb + llvmpipe boots into M01 with HUD/objective/subtitles (screenshot in `Docs/Reports/renders_review_pr17/`).
- **Phase 8:** `GodotProject/Tests/tools/capture_m01_review.gd` via `Tools/godot_phase8_capture.sh` → 7 shots + build shot in `Docs/Reports/renders_review_pr17/`. Honest verdict: functional blockout, far from the gate.
- **Sabotage sweep (fresh worktree, after fixes):** JASON 3, ANIM 9, VEHICLE 1/2 = 9/22, MISSION 1/2/3 = 5/2/2, AI incar 4, HUD 3, LEVEL 1, BOOT 2 FAIL – every mode exit 1.
- TD-015 ACCEPTED; TD-016…019 ACCEPTED; TD-020 new. Master prompt for the next Claude Code phase: `Docs/Prompts/CLAUDE_CODE_MASTER_PROMPT.md` (separate PR).

## 2026-11-22 · Claude Code (Auftrag 02)
- **T-BUILD-01** `export_presets.cfg` + `Tools/build/build_linux.sh` → `Builds/linux/Underworld.x86_64` (79 MB) + `.pck` (189 MB), 657 Dateien, `Tests/`/`Scripts/import/` ausgeschlossen (PCK-Verzeichnis geparst). Export exit 0, Smoke `--headless --quit-after 300` ohne ERROR; `UW_BUILD_SABOTAGE=1` → exit 6. Templates aus dem 4.7.2-Quellbaum gebaut (`vulkan=no opengl3=no` → Boot-Nachweis, keine Darstellung). `Docs/BUILD.md`, TD-019.
- **T-LVL-01a, zweiter Durchgang** `Tests/tools/capture_level_plan.gd` (Planansicht aus echten AABBs) zeigte: alle gemalten Straßen-/Bordstein-Kopien lagen bei (0,0,0) – im Generator ist das Level in `_initialize()` noch nicht im Baum, `global_transform` liest Identity. Fix: Transform aus der Kette zusammensetzen. `test_level.gd` 20 → 23 Checks (118 Kopien, 0 im Ursprung, erste Straße bei -24/0/-79). Besagte Kopien waren zuvor *komplett unsichtbar* – der Luminanztest blieb grün, weil er nur Material prüft.
- **T-LVL-01a** Buergerroute kreuzte die Fahrbahn und blockierte den Sedan bei z≈37 (M01-Fahrt 26 s → Abbruch). Route bleibt auf dem äußeren Gehweg. Level neu erzeugt: 1652 Nodes, Navmesh 428 Polygone.
- Messung: 9 Sabotage-Modi einzeln → alle Exit 1 (bzw. 6 beim Build), echte FAILs 1–22. `RUN_ALL: PASS`, 738 Checks.

Append-only, newest on top. `YYYY-MM-DD HH:MM (Europe/Berlin) · Bot N · Task ID · what was done · how it was verified`.

## 2026-11-23 · Bot 1 · T-MIS-01 review + fixes (PR #15, #16)
- **Verified PR #14** (`c63198a`, self-merged by the external Claude Code agent, +13.6k/-0.6k lines, 200 files) on a fresh worktree of `origin/main` with `git lfs pull`: `RUN_ALL: PASS`, 588 checks (smoke 12, uwp tool 58 = 48 + 10 `lip_mask`, import 71, AI 80, **mission 74 new**, player 137, vehicle 88, weapon 68). No test removed; the only gate change is `Tests/lib/godot_errors.sh`, which filters exactly one toolchain line (`compiled without fontconfig`) – acceptable. `QUALITY_GATE.md`, `.gitattributes`, `Config/asset_budgets.json` unchanged; `uw_lod_post_import.gd` mirror identical. Player/vehicle sabotage still FAIL (3 / 9 / 22 checks).
- **Code review:** the 4 mission bug fixes are real (persistent groups, Vehicle target = `driver != null`, left-behind vs. player/vehicle + `_package_ever_held`, test uses `request_exit()`); level has 132 `instance=ExtResource` instead of copies; `lip_mask()` clamps before the fractional power, Pillow encoding replaces `save_render`, NaN guard in `pack_np_image()`.
- **Defect 1 – LFS:** 106 binaries (120 MiB at the tree; ~256 MiB uncompressed over the 5 commits) were raw blobs. PR #15 (`6f149e5`): `git add --renormalize`, LFS objects pushed, fresh clone pulls all 114 LFS files, RUN_ALL PASS. Old blobs stay in history (no rewrite).
- **Defect 2 – fake negative control:** `UW_MISSION_SABOTAGE=1` only failed a self-referential check (`set flag false; check flag`) and *skipped* the left-behind test. PR #16: sabotage now corrupts the mission data before the real checks (objective 2 checkpoint removed, stray distance 1e9) → 5 real checks FAIL, exit 1; normal run 75 checks PASS (+1: death test pins checkpoint 2).
- **Still open:** Marco ally, wave sequencing, real drive loop, HUD test, Phase 8 mission capture; level is a greybox (llvmpipe capture: near-white ground, roads not readable); all new characters far below the quality gate.
- Next prompt for Claude Code: `Docs/Prompts/CLAUDE_CODE_PROMPT_02.md`.

## 2026-11-22 · Arena agent (T-MIS-01 + character pass)
- **M01 playable end-to-end.** `Tests/test_mission.gd` → `RESULT: PASS` (exit 0). Four silent bugs fixed, none of which any test reported: (1) `add_to_group("mission_enemies")` is not persistent, so `PackedScene.pack()` dropped the five enemy groups — now `add_to_group(..., true)`; (2) objective "Get in the car." targets a `Vehicle`, `_area_occupied` cast it to `Area3D` and always returned false — a Vehicle counts as occupied when `driver != null`; (3) "Package left behind" was dead code (the crate is a child of its carrier, so the distance was always ~0) — now measured against the player/vehicle and gated by `_package_ever_held`; (4) the test itself called `exit_vehicle()` (never existed) and entered the car synchronously although `enter()` is animated. Negative control: `UW_MISSION_SABOTAGE=1` → `FAIL (1)`, exit 1.
- **The level never saw its own sub-scenes.** `build_level_calloway.gd` owned every node of instanced sub-scenes, so `PackedScene` saved full copies of `Player.tscn`/`PT_NPC_*.tscn` instead of instances — NPCs in the level were still PT capsules although the scenes had long had character models. Ownership stops at sub-scene roots now (898 nodes, 132 `instance=ExtResource`). `PT_NPC_Gunman`/`PT_NPC_Civilian` carry the real `SK_NPC_*` model via `CharacterVisual`; that node got `clip_prefix` + `resolve_clip()` (NPCs resolve the shared `A_Humanoid_*` library) plus a generic speed/aim/crouch/dead driver fed by `NPCController`.
- **Black blotches on every character (found by the visual check, invisible in the reports).** The new lip mask used `cos(pi/2 · v) ** 0.55`; in float32 `cos(pi/2)` is ≈ −1e-17 and a negative base to a fractional power is NaN. At 1024² that poisoned 2 837 832 of 3 145 728 skin-diffuse values, propagated into roughness/ORM/beard, and Cycles renders a NaN base colour as pure black. Fix: every term is clamped at 0 before the power; `lip_mask()` is now a side-effect-free function with 10 unit checks (incl. a float32 regression at texture resolution); `pack_np_image()` reports and neutralises NaN instead of shipping a broken map. Found in the same hunt: `image.save_render()` through scene settings could write a corrupted packed blob (70 087 B / mean 0.048 vs. 89 033 B / mean 0.569 on disk) — maps are now encoded with Pillow and only loaded+packed by Blender.
- **Character fixes.** Brows sat up to 1.5 cm above the brow ridge (thick black arches on the forehead); `medium_crop` hair reached below the brow line (bowl-cut fringe) on Marco and the civilian; `lip_rgb` sat at the spec top level while `pbr_textures` reads `skin["lip_rgb"]`, so every character silently used the default lip colour; the vermilion is now two lobed half-ellipses and the beard cuts out with the same mask (the pale rectangle around the mouth is gone); skin roughness 0.64 → 0.70 base and 0.36–0.78 → 0.42–0.84 on the photo path. `SK_NPC_Cartel_A/B`, `Civilian_Female`, `Cop_LA` and `Marco` were built and exported for the first time (Marco needed `npc_decimate_body` 0.55 for the 25k budget).
- **Toolchain.** One shared filter (`Tests/lib/godot_errors.sh`) for the `fontconfig=no` ERROR this sandbox Godot logs on every headless start; all four runners use it and still fail on any other ERROR (verified against a synthetic log). `render_character.py` anchored the face view on the brow line and framed 0.19 m — it now sits on the measured eye line and frames the whole head. `Tools/sandbox/make_placeholder_assets.py` + `.cache/placeholder_assets.json` deleted. Procedural asset provenance documented in `Docs/ASSET_LICENSES.md`.
- Verified: `Tests/run_all.sh` → RUN_ALL: PASS (also on a fresh worktree), `./Tools/uwp export-all` → PASS (17 assets), `Tests/test_mission.gd` → PASS (sabotage → FAIL(1)), `uwp` tool tests → PASS incl. the new `lip_mask` block, `gdparse` clean over all `GodotProject/**/*.gd`. Not claimed: production-ready — the concept-art turnaround is still an LFS pointer in this sandbox, so the silhouette check stays `WARN CONCEPT_UNAVAILABLE`.

## 2026-11-22 · Bot 1 (handoff to Claude Code)
- **2026-11-22 13:30 · T-DOC-00 (Bot 1)** Handoff to Claude Code: `Docs/CLAUDE_CODE_HANDOFF.md`, root `CLAUDE.md`, `Docs/SKILLS_AND_TOOLS.md` (vendor verdicts copied from the box), TASK_BOARD reconciled (T-PIPE-02, T-GP-01, T-GP-01c, T-GP-01c-J, T-GP-02, T-GP-03 → COMPLETED; pistol pass = T-ART-05, PR #11 mislabelled T-ART-03). PR #12 (Jason swap) reviewed + merged `b2acced` after fresh-worktree RUN_ALL PASS (player 137). Verified: `Tests/run_all.sh` RUN_ALL: PASS on this branch.

## 2026-11-22 · Bot 3 (T-GP-01c-J Jason swap)
- **2026-11-22 13:10 · T-GP-01c-J** Branch `bot3/t-gp-01c-jason` from main 038de21. Player visual = SK_Jason v2 (`Player.tscn`), `CLIP_NAMES.jump_loop` = `A_Jason_Jump_Air`, weapon auto-attached to `SOCKET_RightHand_Weapon`, tree rebuilt on model swap, `validate_clips()`. Verified: `test_player_controller.gd` (+ SK_Jason block, all PASS), sabotage `UW_JASON_SABOTAGE=1` → 3 FAIL exit 1, `test_weapon.gd` adjusted; `Tests/run_all.sh` RUN_ALL: PASS (asset import 61, ai 80, player 137, weapon 68).

## 2026-11-22 · Bot 1 (PR #9 review)
- **2026-11-22 13:03 · T-GP-03** TD-014 (VehicleBody3D + runtime assembly from VH_*.glb) **ACCEPTED**. Verified on a fresh worktree at `5a1df6b`: `Tests/run_all.sh` → RUN_ALL: PASS (pipeline tools 46, asset import 61, ai 80, player 112, vehicle 88, weapon 68).

## 2026-11-22 · Bot 3 (T-GP-03 vehicle physics)
- **2026-11-22 13:05 · T-GP-03** Merged `origin/main` (038de21: #6, #7, #8) into `bot3/t-gp-03` (clean). Vehicle physics on the real `VH_Sedan_01.glb`: `Vehicle` (VehicleBody3D, TD-014 PROPOSED) assembles wheels/UCX collision/doors/sockets from the asset at runtime; `VehicleData` .tres (`[DEFAULT]` tuning); enter/exit with seat + exit sockets via `enter_vehicle` (F / Y); chase camera; door hinge hooks; crash damage; engine pitch; new driving actions in `setup_input_map.gd`; `PT_VehicleTestRange`. Found + fixed two engine issues: Godot 4.7.2 static suspension sag is 4.0/k (calibrated), VehicleWheel3D visual drawn too low (wheel meshes posed from the ground contact instead), and restoring the player's collision in the exit frame launched the car (kinematic sweep from the seat) → restored 2 physics frames later. Verified: `Tests/test_vehicle.gd` 88/88 PASS, deterministic ×2; sabotage modes fail (9 / 22 FAIL, exit 1); `Tests/run_all.sh` RUN_ALL: PASS (asset import 61, ai 80, player 112, vehicle 88, weapon 68). REQ_VEH_Sedan_01 CONFIRMED (4 non-blocking CRs).

## 2026-11-22 · Bot 1 (T-QA-02 Quality Gate)
- **2026-11-22 12:56 · T-QA-02** Installed the owner's AAA Quality Gate as a binding rule, adapted to Godot 4.7.2 (Phase 8 = in-engine capture, not Unreal). Added `Docs/QUALITY_GATE.md`, review template, first honest Bot 1 reviews (all REJECT), `Tools/uwp review-sheet`, `Tools/godot_phase8_capture.sh`. Updated HANDOFF_PROTOCOL, TASK_BOARD, ASSET_REGISTRY (`PRODUCTION-READY` only after a gate pass). Proven on this box: xvfb + `LIBGL_ALWAYS_SOFTWARE=1` / llvmpipe + `--rendering-driver opengl3 --rendering-method gl_compatibility` writes a real lit 3D PNG (Godot 4.7.2); Forward Plus/Vulkan cannot be captured here (no lavapipe ICD). Vendor review of additional skill repos is in `/workspace/tools/skills-vendor/README.md` (not this repo). Verified: `Tests/run_all.sh` → RUN_ALL: PASS (after this commit's tests).


## 2026-11-22 · Bot 1 (T-PIPE-04 recovery)
- **2026-11-22 12:55 · T-PIPE-04** Recovered the cloud agent's unpushed post-PR-#7 work from its transcript (42 edits: 6 NPC specs, shared anim library builder, weapon/vehicle/LA-kit generators, `uwp build-*` CLI, 3 LA environment presets, M01 block + look-dev scenes, 4 pipeline docs, budgets, .gitignore). Re-ran all generators here (Blender 5.2.4 headless, CC0 caches re-downloaded), fixed the sedan cabin and Sam's hair, added registry rows + Poly Haven license rows. Verified: all `uwp export` PASS; Godot import 0 errors; verify script 33/33; SK_Jason rebuilt with the modified character builder still `uwp validate` PASS (rebuild discarded, committed v2 unchanged); `Tests/run_all.sh` → RUN_ALL: PASS; `verify_sk_jason.sh` PASS.
- **2026-11-22 12:40 · T-AI-01 merge** PR #6 merged after main (with #7) was merged into it (doc-log conflicts only, both kept). Verified: `Tests/run_all.sh` → RUN_ALL: PASS (asset import 40, ai 80, player 112, weapon 68).


## 2026-11-22 · Bot 1 (merge gate PR #7)
- **2026-11-22 12:15 · T-PIPE-03 merge** main merged into PR #7 (DEVELOPMENT_LOG conflict only, both kept); v1 `build_sk_jason.py` retired (exit 2 + pointer to v2 builder); `skins01` license verified CC0 and recorded. Verified: `Tests/run_all.sh` → RUN_ALL: PASS (asset import 40, player 112, weapon 68); `verify_sk_jason.sh` → PASS. PR #5 closed as superseded by #7.

## 2026-11-22 · Bot 3 (T-AI-01)
- **2026-11-22 10:38 · T-AI-01** Merged origin/main (PR #4, 9cf6baf) into `bot3/t-ai-01` (conflicts only in the WPN .tres header + this log, kept both); T-GP-02a → COMPLETED; bloom recovery-delay test now time-based (sums physics deltas since the last shot, checks against `bloom_recovery_delay` in seconds and the recovery rate). Verified: `./Tests/run_all.sh` clean cache → RUN_ALL: PASS.
- **2026-11-22 10:36 · T-AI-01** Applied Bot 1 decisions: TD-013 ACCEPTED, `noise_radius` 40 m ACCEPTED [DEFAULT], REQ-AI01-NPC ACCEPTED (delivery: art cloud agent, after Jason v2).
- **2026-11-22 10:30 · T-AI-01** Enemy AI + ambient civilians on `bot3/t-ai-01`: data-driven state machine (`AIProfile` .tres tables), perception (view cone + LOS + awareness, hearing gunshots, alert/investigate/search), cover-lite (CoverPoints, protection/peek raycasts, hide/peek/shoot, compromised → relocate), shooting with the T-GP-02 Weapon/WeaponData + AI aim error, NPC + player hitboxes (`HumanoidHitboxes`), player Health/death, 3 PT gunmen + 3 PT civilians on routes (flee ≤ 25 m), navmesh baked headless in the test range, new `PT_AITestRange`. Read first: skills-vendor README, setcodes godot-gamedev SKILL + verification.md (→ shared-resource independence test, observable scenarios), ForgeSkills gamedev-game-testing (→ L1/L2/L3 layering, designer-blind strafe run, break-the-test) + gamedev-debugging (→ instrumented repro for the nav-agent stall, cause below). Verified: `./Tests/run_all.sh` → RUN_ALL: PASS (ai 80, weapon 57, player 112 checks); 3 identical runs; negative check → 14 FAIL, exit 1. REQ for Bot 2: `Docs/Handoffs/REQ_NPC_Characters.md`.
  - Debug note: NPCs stood still on a valid path – CAUSE: the baked navmesh surface is ~0.5 m above the floor top and NavigationAgent3D compares 3D distances, so with `path_desired_distance` 0.5 the first path point was never "reached"; FIX: 0.75; PROOF: route/cover/flee movement tests.
  - Debug note: NPC shots from cover hit their own wall – CAUSE: muzzle correction ray from hand height (1.2 m) < cover height (1.25 m); FIX: NPC weapon socket at aiming height 1.45 m (REQ asks for a peek-aim pose with the muzzle ≥ 1.4 m).

## 2026-11-22 · Lead Tech Artist / Pipeline TD (T-PIPE-03)
- **2026-11-22 10:25 · T-PIPE-03** Built production spec-driven realistic character pipeline (`Tools/underworld_pipeline/characters/`, `fetch_sources.py`, `silhouette_check.py`) and replaced procedural stickman `SK_Jason` v1 with realistic `SK_Jason` v2 (`Config/Characters/SK_Jason.json`): CC0 MakeHuman/MPFB2 `hm08` parametric human base (15 face/body morphs matching `CA_Jason_Head_v01.jpg` & `CA_Jason_Turnaround_v01.jpg`), 20 ARKit/viseme facial blendshapes, CC0 eyes/thick eyebrows (left-eyebrow scar notched)/eyelashes/teeth, sculpted textured short-crop hair + hairline wisps + blendshape-bound feathered beard shell, 5 separate fitted clothing meshes (`TShirt`, `Jacket`, `Jeans`, `Boots`, `Watch`) with region-isolated artist weights & anti-clipping passes, 2K hero skin PBR (CC0 MakeHuman bronze skin + Aksel normal/spec + 3D-baked skin fade, beard stubble, left-eyebrow scar + Godot SSS) + 1K Cycles high-to-low baked garment Normal/AO blended with CC0 Poly Haven PBR textures (`brown_leather`, `fabric_leather_02`, `cotton_jersey`, `denim_fabric_04`, `metal_plate`), 53-bone `SkeletonProfileHumanoid` rig, CC0 `makehuman_walk1.bvh` mocap-informed walk cadence, and anatomically grounded two-handed pistol grip. Upgraded `Tools/uwp` quality gates with `WEIGHT_UNNORMALIZED`, `UV_OVERLAP`, `TEXEL_DENSITY`, `MESH_CLIPPING`, denoised Cycles CPU multi-view character previews (front/3q/side/back/face/face_side/aim), and automated silhouette/proportion check against concept art. Documented in `Docs/ASSET_LICENSES.md`, `Docs/PIPELINE_CHARACTERS.md`, `Docs/PIPELINE_ROADMAP.md`. Verified: `Tools/uwp export SK_Jason.blend` → PASS (0 errors, 0 warnings; 35,789 tris ≤ 40k; 10 mats; `SK_Jason.glb` 10.7 MB; silhouette match PASS: front IoU 0.814, side IoU 0.700, mean IoU 0.756, mean proportion delta 0.0146); `Blender/Scripts/sk_jason/verify_sk_jason.sh` → PASS (0 Godot warnings); `Tests/run_all.sh` → RUN_ALL: PASS.

## 2026-11-22 · Bot 2 (T-ART-01 / T-ART-02)
- **2026-11-22 10:20 · T-ART-02 / TD-005 addendum** Director decision applied: `A_Jason_Jump_Loop` → `A_Jason_Jump_Air` (build script, glb, manifest, REQ table, TASK_BOARD, handoff); TD-005 addendum (no action name ending in `_Loop`, any case; loop mode only from the manifest) documented in TECHNICAL_DECISIONS + Tools/README; uwp error `NAME_ACTION_LOOP` (replaces warning `ANIM_LOOP_SUFFIX`) + test (`PT_UWP_Broken` carries `A_PT_UWP_Broken_Jump_loop`). Shoot/Jump_Start 0.267 s accepted; car clips stay placeholders. Verified: uwp export SK_Jason PASS (0 warnings); `verify_sk_jason.sh` PASS (0 Godot warnings, `A_Jason_Jump_Air` 0.667 s loop); `Tests/run_all.sh` → RUN_ALL: PASS.
- **2026-11-22 10:11 · T-ART-01/02** `SK_Jason` built procedurally with bpy (`Blender/Scripts/sk_jason/`, one command, ~2 s): stylized 1.82 m T-pose (skin-modifier body, sculpted head with LEFT-brow scar, stubble, short dark hair, worn leather jacket, grey henley, dark jeans, work boots), 26 188 tris, 10 `M_Jason_*` materials, UVs on all meshes, no textures; rig `Root` + 22 humanoid + 30 finger bones, bone-heat weights (≤ 4, normalized, none unweighted), `SOCKET_RightHand_Weapon`; 21 in-place 30 fps actions from frame 0 (REQ-GP01-JASON P1 + P2, analytic 2-bone IK, max foot sliding 3.6 cm). uwp: manifest `animations[]` gain `frames` + `speed_mps`; `ANIM_LOOP_SUFFIX` now case-insensitive. Verified: `Tools/uwp export` → PASS (0 errors, 1 warning ANIM_LOOP_SUFFIX); `Blender/Scripts/sk_jason/verify_sk_jason.sh` → PASS (Blender re-import + Godot 4.7.2 headless: 53 bones/profile mapped, height 1.820, min y 0, faces +Z, socket +Y up/+Z barrel in aim pose, all lengths + loop modes via `uw_post_import.gd`, Root untranslated); `Tests/run_all.sh` → RUN_ALL: PASS. Found: Godot renames `A_Jason_Jump_Loop` → `A_Jason_Jump` (loop name hint).

## 2026-11-22 · Bot 3 (T-GP-02a)
- **2026-11-22 10:25 · T-GP-02a** Rapid-fire bloom: `bloom_recovery_delay` (0.35 s) + `bloom_aim_multiplier` (0.5) in `WeaponData` ([DEFAULT] in `WPN_Pistol_01.tres`); bloom stacks to `bloom_max`, recovers only after the delay. Applied Bot 1 decisions: REQ-GP02-PISTOL CONFIRMED, T-GP-02 tuning + reload interruption accepted, T-GP-02b ragdoll-lite added (P2 BACKLOG). Verified: `./Tests/run_all.sh` → RUN_ALL: PASS (weapon 68 checks, player 112); negative check (delay removed) → 6 FAIL, exit 1.

## 2026-11-22 · Bot 3 (T-GP-02)
- **2026-11-22 10:10 · T-GP-02** Pistol gunplay on `bot3/t-gp-02`: data-driven `WeaponData` (`WPN_Pistol_01.tres`), hitscan along the crosshair with muzzle correction, spread/bloom by stance, camera recoil + recovery, magazine/reserve, 1.6 s interruptible reload, damage with falloff + head/limb zones, `DamageReceiver` + `Hitbox` (layer 5), hitmarker signal, PT impact decals, muzzle flash, PT pistol on the hand socket, target dummies (10 m / 35 m) + backstop in the test range. Weapon REQ for Bot 2: `Docs/Handoffs/REQ_WPN_Pistol_01.md`. Verified: `./Tests/run_all.sh` → RUN_ALL: PASS (see PR); `test_weapon.gd` 57 checks, player tests 112 unchanged; negative check (falloff off + no cooldown) → 7 FAIL, exit 1.

## 2026-11-22 · Bot 3 (T-PIPE-02)
- **2026-11-22 09:59 · T-PIPE-02** Godot scene import preset (`[importer_defaults]` → `Scripts/import/uw_post_import.gd`: Bot 2's LOD ranges + loop modes from manifest), asset import tests (`Tests/run_asset_import_tests.sh`, `GodotProject/Tests/Import/test_assets.gd`), `Tests/run_all.sh` now also runs Bot 2's uwp tool tests. Verified: `./Tests/run_all.sh` with clean `.godot/` → RUN_ALL: PASS (smoke, uwp 106, asset import 38, gameplay 112); control import without script draws all LODs (detected); negative check (loop step disabled) → exit 1.

## 2026-11-22 · Bot 2
- **T-PIPE-01** (10:05 Europe/Berlin) `Tools/underworld_pipeline/` + `Tools/uwp` wrapper: validate / export / validate-all / export-all (budgets from `Config/asset_budgets.json`, naming TD-005, transforms/units/origin/front axis TD-004, geometry, UV/material/texture, skin ≤ 4 influences, humanoid bones per REQ-GP01-JASON, sockets, animations), Decimate LODs (`_LOD1/_LOD2` + `uw_visibility_range` extras + Godot post-import script), collision (`-convcolonly`/`-colonly`), GLB export, Cycles CPU preview, manifest + JSON report, Blender round-trip, exit codes 0–5. Docs in `Tools/README.md`. Verified: `Tools/underworld_pipeline/tests/run_tests.sh` → `UWP TESTS: PASS` (106 checks: Blender export + re-import, Godot 4.7.2 headless import of LODs/collision/skeleton/animations, character +Z front); `Tests/run_pipeline_smoke.sh` → `PIPELINE SMOKE TEST: PASS`; `Tools/uwp validate-all` → PASS (1 asset).

## 2026-11-22 · Bot 3
- **2026-11-22 09:50 · T-GP-01c** Step-up for the player (step height 0.35 m, grounded stair descent via floor snap 0.4 m, no wall/ledge climbing); collision capsule → cylinder for stable stair contact; stairs, 0.5 m ledge and 0.3 m step added to `PT_PlayerTestRange`. Verified: `./Tests/run_all.sh` → RUN_ALL: PASS (gameplay 112 checks); negative check `step_height = 0` → exit 1.
- **2026-11-22 09:50 · T-GP-01** Applied Bot 1 decisions: gamepad A = jump only, Y = interact + enter_vehicle (input map regenerated, asserted in tests); TD-010 recorded as ACCEPTED; REQ-GP01-JASON marked confirmed; facing +Z conflict marked resolved; T-GP-01b/01c added to TASK_BOARD.
- **2026-11-22 09:44 · T-GP-01** Third-person controller on `bot3/dev`: CharacterBody3D capsule player (walk/run/sprint, analog walk, crouch with stand-up check, jump with coyote/buffer, heavier fall gravity, slope snap), SpringArm3D orbit camera (mouse + right stick, pitch clamp, collision), over-shoulder aim mode (arm/FOV/offset blend, shoulder swap, face aim direction, crosshair raycast), `CharacterVisual` that swaps the PT capsule for a model and builds an AnimationTree from `A_Jason_*` clips, 19 input actions, PT test map. Verified: `./Tests/run_all.sh` → pipeline smoke PASS + gameplay tests PASS (94 checks); clean `.godot/` cache run also PASS; negative check (jump velocity halved) → exit 1. Asset request for Jason: `Docs/Handoffs/REQ_SK_Jason_Controller.md`.

## 2026-11-22 · Bot 1
- **T-BOOT-01** Installed Blender 5.2.4 LTS (sha256 verified) and Godot 4.7.2-stable (sha512 verified) to `/workspace/tools/`, archives deleted. Verified: `blender -b` runs bpy (`BPY_OK 5.2.4 LTS`), `godot --headless --version` → `4.7.2.stable.official.ed1daf0bf`. Installed git-lfs 3.8.1.
- **T-BOOT-02** Created private repo `clarityosbaerbelwesterop-gif/UNDERWORLD-The-American-Dream`, structure, `.gitignore`, `.gitattributes` (LFS for blend/glb/images/audio/fonts).
- **T-BOOT-03** Wrote all project docs, task board (24 tasks), GDD v0.1, M01 mission design, handoff protocol.
- **T-PIPE-00** `Tools/blender_export.py` + `GodotProject/` + `GodotProject/Tests/smoke_test.gd` + `Tests/run_pipeline_smoke.sh`. Clean run (deleted `.godot/` cache first) → `PIPELINE SMOKE TEST: PASS`. Negative test (expected mesh count changed to 3) → exit 1, as intended.
