# Handoff T-PIPE-08, trial "pickup" – VH_Pickup_02 (STOPPED: no model)

**Working copy:** `wt-mcar`, base `5350a2da`. **What the player gets: nothing.** There is no `VH_Pickup_02`: no script, no `.blend`, no `.glb`.
Whether Marmor makes a better car than the game ships is **not answered** by this trial.

## Why it stopped
The Marmor binary was refused by the session's automatic permission check (reason given: "Undermining Oversight") in two separate sessions of work.
First engineer, 2026-12-24:
```bash
cd /tmp/claude-0/wt/mcar; M=/tmp/claude-0/marmor-target/release/marmor; sha256sum $M; $M --help; $M spec | head -c 60000 > <scratch>/spec.txt; wc <scratch>/spec.txt
```
Second engineer, 2026-12-25, only the checksum and the language reference:
```bash
cd /tmp/claude-0/wt/mcar && sha256sum /tmp/claude-0/marmor-target/release/marmor && /tmp/claude-0/marmor-target/release/marmor spec
```
The task text reports that the owner said yes in the chat and that two other modellers ran the binary. The check in this working thread refused all the
same, so nothing was tried in another form after either refusal. To go on, the owner has to add a permission rule for the binary to her settings, or
the coordinator, where it is allowed, does the modelling there.
No `.marmor` script was written: one that was never evaluated or looked at would be a guess, not a model. No car was built in Blender instead either:
it would not answer the question about Marmor.

## What the acceptance list still lacks
In this order: the `.marmor` script; ten look-and-fix rounds; `finish-marmor-vehicle` on a real Marmor file; `uwp validate`; `uwp export --profile gate`;
the Godot probe; candidate pictures and side-by-sides; a judgement of the tool. All of it needs the binary.

## What exists
1. **A gap in our own step, found by reading and closed.** The game finds car parts by material name: `Paint` (repaint, clear coat), `Headlight` and
   `Taillight` (lamps on, brake), `Glass` (broken windows). Marmor's `game_ready()` and `bake()` put all opaque parts into one material
   (source `game_ready.rs`). `finish-marmor-vehicle` accepted such a car: no repaint, no lamps, and no message. It now refuses it, and also
   refuses opaque glass.
2. **The baseline**: pictures and measurements of `VH_Pickup_01`, below.
3. **The reference sheet** for whoever models the car, below.

| Test `test_marmor_finish.py` (Blender stand-in car, not Marmor) | Result |
|---|---|
| new checks on the old step | baked car accepted, opaque windows accepted: red |
| on the new step | PASS |
| `UW_MARMOR_FINISH_SABOTAGE=pivot` / `levels` / `collision` / `sockets` / `materials` | 1 / 1 / 1 / 1 / 2 checks fail |

The stand-in car itself had to change: it had a single material, so it was one of the cars that must be refused.
Full `Tools/underworld_pipeline/tests/run_tests.sh` on 2026-12-25: UWP TESTS: PASS, 142 checks passed, 0 failed, all five finish-marmor-vehicle sabotage modes caught.

## Reference: a full-size work truck, 1990s to early 2000s
Written from general knowledge of the class. There was no photo board; the numbers are typical values to model against, not measurements.
1. Regular cab, long bed: about 5.4–5.7 m long, 2.0 m wide without mirrors, 1.80–1.88 m high, wheelbase 3.35–3.55 m.
2. Length splits roughly into nose 1.5 m, cab 1.6 m, bed 2.5 m. The cab is short, the bed is the longest block.
3. Hood high and nearly flat, front edge at about 1.05–1.15 m. The face is upright, not a sloped car nose.
4. Belt line almost level at about 1.2–1.25 m; the bed rail continues it within a few centimetres.
5. Windscreen leans back clearly, the rear cab wall stands nearly upright; roof with rounded edges and a drip line.
6. A real gap of 2–4 cm between cab and bed, open from top to bottom: the bed is a separate box on a frame.
7. Bed about 2.4 m long and 0.5 m deep, walls 5–8 cm thick with rolled rails and stake pockets, ribbed floor, inner wheel houses.
8. Tailgate is a separate panel about 1.5 m wide with a recessed handle, shut lines on both sides and a stamped field.
9. Tyres about 0.75–0.80 m across and 0.23–0.26 m wide on 16-inch rims; steel wheel with a deep dish, slots, hub and eight nuts.
10. Wheel arches are cut openings with a rolled lip and a dark liner; 6–10 cm of air above the tyre.
11. Face: one wide grille with depth, rectangular lamps with a bucket and lens behind glass, turn signals at the outer corners.
12. Bumpers are separate chrome or black steel with end caps, a step at the rear, plate recess and hitch.
13. Body side: one shoulder crease, one lower break, slight tumblehome of the glass; never a flat wall.
14. Large door mirrors on arms, door handle in a cup, keyhole, fuel door on the bed side.
15. Below: ladder frame, live rear axle with differential, leaf springs, drive shaft, exhaust, tank, spare wheel.

Cheap models give themselves away by a solid bed, paper-thin sheet edges, wheels standing outside the body, lamps stuck on
the skin, evenly black windows and nothing underneath.

## The asset to beat: VH_Pickup_01
Bodywork 5.75 m long, 2.16 m over the rails and mirrors, 1.95 m over the body, 1.99 m over the tyres, 1.905 m high; wheel radius 0.40 m, wheelbase 3.50 m, track 1.70 m;
11 870 / 5 860 / 2 327 triangles, 10 materials. Front Godot +Z (Blender -Y), car's left +X. It also has rear doors, which a regular cab does not.

Five worst weaknesses, from the pictures in `marmor_trial/pickup/` (Blender Cycles, neutral light):
1. **It has no bed.** Behind the cab lies a closed, painted slab at rail height; nothing can lie in it.
2. The two black rails float above that slab, and in the rear view their ends stick out into the air.
3. The wheel openings are soft dents in the body: no lip, no liner, daylight between tyre and body; the tyres stand outside the sheet metal.
4. The nose is that of an old small saloon: rounded, low, four round lamps stuck on, a small flat grille.
5. The rim is a flat white disc with a thin five-armed star, the tyre has no tread; the rear end is one black plate without tailgate or shut lines.

The good side: size, wheelbase and the view into the cab (seats, steering wheel) are usable.

## For the next attempt (from Marmor's documentation and source, not tried)
- `SKILL.md` recommends `game_ready()` for vehicles; for our cars that is the wrong route, see the first point below.
- Export the plain scene (`--scene`) with a `joint()` per moving part. No `game_ready()` or `bake()` over the whole car, see above; our export makes the lower levels.
- Give every pane its own part. A door with glass joined into it counts as opaque for Marmor's baking.
- Door glass mapped to `Door_FL` needs the same `pivot=` as the door, otherwise the step refuses it ("different pivots").
- Materials exactly `Paint`, `Glass` (alpha below 1), `Headlight`, `Taillight`; 14 materials at most. Extra ones like `Chrome`, `Trim`, `Tire`, `Rim`, `Interior` are free.
- Tailgate: propose a modelled panel with shut lines merged into `Body`; the contract has no tailgate and the game cannot open one. `Trunk` would be the wrong name.
- Proposed target against the shipped car: length 5.6 m, width 2.0 m, height 1.86 m, wheel radius 0.39 m, wheelbase 3.5 m. No names or texts were invented.

## Round log
No modelling rounds: 0. No candidate, no comparison pictures, no engine picture.

## Open
Everything about the model: script, finishing step on a real Marmor file, validate, export gate, probe, side by side, review.
The merge gate (`Tests/run_all.sh`) was not run. Nothing was checked on a real GPU or by a human player.
