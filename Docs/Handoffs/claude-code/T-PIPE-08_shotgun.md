# Handoff T-PIPE-08, trial "shotgun": WPN_Shotgun_02 made with Marmor (CANDIDATE, not in the game)

**What the player gets now: nothing yet.** The new pump shotgun exists as a finished-through-pipeline candidate beside the shipped
one. Whether it replaces `WPN_Shotgun_01` is decided after an independent review and the owner's look.
Working copy `wt-mkit`. Two engineers in a row (the first was cut off by a usage limit); this note was written by the second.

## Verdict of the trial
Marmor gives a clearly better shotgun than the one the game ships: real openings, a stock with a curved wrist, a round guard, wood that
reads as wood. It costs 2.6 times the triangles (inside the budget). It is still short of the best shooters seen at arm's length: see "Open".

## Reference: what a pump shotgun of this class looks like (from general knowledge, no single model copied)
1. About 1.0-1.05 m long with an 18-20 inch (0.46-0.51 m) barrel; stock from trigger to pad about 0.35 m.
2. Bore 18.5 mm, barrel 22-23 mm outside at the muzzle, 27-28 mm at the chamber: it tapers.
3. The magazine tube (25 mm) hangs directly under the barrel, the axes about 30 mm apart, almost as long as the barrel.
4. The receiver is one slim block, 36 mm wide, 60-65 mm high, 0.21 m long: rounded on top, flat sides, sloped at the rear.
5. The ejection port is on the right only, 75 mm long, with the bright bolt behind it and the extractor in it.
6. The loading port is underneath, in front of the guard; a shell or the carrier is visible in it.
7. The guard is a thin round bow on its own plate; two cross pins hold the plate; the safety is a button through it.
8. The trigger is a thin curved blade in the rear half of the guard.
9. The wrist is the thinnest place of the wood, about 45-50 mm high and 33 mm wide, and drops about 30 degrees.
10. The comb lies 35-40 mm under the rib line, the heel 45-55 mm; the belly runs straight to the toe.
11. The rubber pad is 17-25 mm thick with vent slots and a thin spacer line, and as wide as the wood.
12. The fore-end is a round wooden sleeve around the tube with ring grooves, joined to the bolt by two flat action bars.
13. A clamp with a cross screw ties barrel and tube together near the muzzle; the cap of the tube is fluted.
14. A narrow vented rib on posts with a small brass bead.
15. What cheap models get wrong: a closed muzzle, a painted port, a board-shaped stock, a guard bent from three straight lines, one plastic look.

## The shipped WPN_Shotgun_01: five worst weaknesses
1. No bore: barrel and tube end in flat black discs. 2. The ejection port is a line drawn on the LEFT side; the right side is empty and
the metal shows a tread-plate pattern. 3. The stock is a flat board with vertical planks, rust streaks and an oval line as "grip".
4. The guard is a bent wire of three straight pieces beside the receiver, the trigger a white leaf. 5. No loading port, bolt, pins, safety, clamp or sling points.

## What was built
`Blender/Source/Weapons/WPN_Shotgun_02/`: the script `.marmor` (139 lines, 27 parts, the source of the mesh), `.finish.json` (part map), `.blend`.
`Assets/Weapons/WPN_Shotgun_02/`: the exported `.glb`, 3.9 MB. The raw `.glb` is an intermediate and not committed.

| | shipped 01 | trial 02 | budget |
|---|---|---|---|
| triangles LOD0 / 1 / 2 | 2 760 / 1 352 / 672 | 7 282 / 3 640 / 1 816 | 8 000 |
| length | 1.10 m | 1.005 m (18.0 inch barrel from the breech at y=-0.246) | |
| textures | 3 (D, N, ORM) | 3 at 2048 px, one material | 2048 (hero) |
| moving parts | slide, magazine, trigger | the same + bolt and shell | |

Rebuild (the binary is pinned in `marmor_run.py`; see `T-PIPE-08.md` for who may use it):
```bash
UW_MARMOR=<marmor> Tools/uwp build-marmor Blender/Source/Weapons/WPN_Shotgun_02/WPN_Shotgun_02.marmor --out /tmp/raw.glb
Tools/uwp finish-marmor-weapon /tmp/raw.glb --spec Blender/Source/Weapons/WPN_Shotgun_02/WPN_Shotgun_02.finish.json
Tools/uwp export Blender/Source/Weapons/WPN_Shotgun_02/WPN_Shotgun_02.blend --profile gate
```
`finish-marmor-weapon` (`Tools/underworld_pipeline/weapons/marmor_finish.py`) adds the weapon contract: part names, origins on the pivots,
welding, `SOCKET_Grip/Muzzle/Eject`, the rig and the Fire/Reload/Empty clips of the shipped weapons, one convex hull, JPEG colour maps. It refuses, naming
the cause: a gun pointing backwards, a missing, unmapped or doubly mapped part, a port on the left, a pivot outside its part, a `.blend` of another generator.

## Proof
| Run | Result |
|---|---|
| `uwp validate`, `uwp export --profile gate` | PASS, 0 errors, 0 warnings |
| `tests/test_marmor_weapon.py` (stand-in of boxes, no Marmor needed) | 14 checks pass |
| `UW_MARMOR_FINISH_SABOTAGE=pivot` / `weld` / `collision` / `sockets` | 3 / 1 / 1 / 1 checks fail |
| `tests/test_marmor_finish.py` (cars share helper code) | 22 checks pass |
| Godot probe `Tests/tools/capture_shotgun_trial.gd` headless, the gun in the real `Weapon` node of an NPC | 6 checks pass |
Seen red on a real fault: Godot's import dropped the one-frame peak of the Fire clip, the pump moved 70 instead of 78 mm; the step now holds the peak
for a frame. **The shipped shotgun has the same single-frame peak in `props/weapons.py`** (not measured, not changed).
Both tests are in `Tools/underworld_pipeline/tests/run_tests.sh`; that whole script and the merge gate were not run.

## Look-and-fix rounds (1-6 by the first engineer, reconstructed from files and command log; 7-10 by the second)
1. Test of the curved stock alone: expressible. 2. All parts in grey: loading port and bore added, shells joined wrongly -> `add`.
3. First materials: the presets scale wear by part size, far too wide on a barrel. 4. Wood along the stock, wear in millimetres.
5. Own steel from noise layers, 2048 px. 6. Wrist, port and side grooves redrawn, joints.
7. Rendered from the exported file: painted-looking wear stripes on the receiver, orange blotches on the fore-end, white pins, fat wrist.
8. Slimmer wrist and grip, wear cut to a third, pins in steel, thicker trigger; the steel still looked like camouflage.
9. Calmer steel, extractor no longer flush with the bolt face, bolt shortened so that it stays inside when racked: side by side with 01.
10. Action open, shell half way in, seen from behind: works; the shadow under the fore-end was noticed (open).

## What the tool was good and bad at
Good: compact text source, diffable and rebuilt in 17 s to 4 min; lofts and sweeps with formulas; booleans that stay closed; bevels by selection; named parts with
joints; wear, dirt and checkering painted in 3D without UV work; one baked atlas; a lint that found flickering faces.
Bad: material presets are tuned for objects of one metre and need values in millimetres; the wood preset gives short dark dashes, not long grain;
the bake covers only 47 % of the texture (2.4 px per mm), so fine wear is coarse up close; 30 overlap warnings for parts that are meant to sit in each
other; no weld, sockets, clips or naming for our contract (our step does that); occlusion is baked in the closed pose only.

## Own scores (0-5, by the maker, not a review)
Silhouette 4, proportions 4, construction 4, materials 3, texture sharpness 3, moving parts 4. Shipped 01 by the same measure: 2, 2, 1, 1, 2, 2.

## Open / not claimed
- Not seen on a real GPU, not played, not judged by the owner or an independent reviewer. Not in the combat database or the catalog.
- Tube shows a dull band (baked shadow) where the fore-end rests, for the quarter second while it is racked.
- Wood grain is dashed at arm's length; guard edge still a little speckled; rings of the fore-end have 20 sides.
- PROPOSED text on the asset: "12 GA 2-3/4 IN" (generic calibre mark, left side). No brand, no serial number.
- Wiring would need: `combat.json` entry with id `WPN_Shotgun_02` (the clips are named after the id) or a switch of `asset`/`scene` plus renamed clips;
  a row in `LongGunHold.GUNS` (measured: fore (0, 0.022, 0.41), near 0.32, butt 0.302, stock -0.043 to be tuned); audio binding; pickups; catalog row.

- In the engine picture the left hand stops short of the fore-end with BOTH guns (the hold, not the model); and because the trial gun borrows the
  row of 01 (`butt` 0.380), its stock ends about 8 cm in front of the shoulder. Both need the row above and a look at the hold.
- `uwp catalog check` (part of `run_tests.sh`) FAILS while the asset has no catalog row: "uncatalogued asset on disk". The coordinator owns
  `Config/Content/catalog.json` and has to add the row at the merge (same for the two duty gear props).

## Pictures (`marmor_trial/shotgun/`)
Blender Cycles: `candidate_4_angles`, `shipped_4_angles`, `side_by_side_whole`, `side_by_side_close`, `candidate_moving_parts`.
Godot Forward+, software renderer (lavapipe, no graphics card): `in_engine_shipped_left_trial_right`.
