# Handoff T-VEH-06 – greenhouse on the body, steering socket fixed (C5)

**Branch:** `agents/claude-code` · commits `4263eaa` (WIP) + `0915e7e` + docs; final sha in the journal · **Owner:** Claude Code (C5: `Tools/underworld_pipeline/vehicles/**`, `Assets/Vehicles/**`, `Blender/Source/Vehicles/**`)

## Why
1. **GPU acceptance bug #14:** the cars read as roll cages.
   - A/B/C pillars were round tubes standing outside the glass.
   - The side glass stood upright at the roof width, 20 cm inside the belt line, leaving an open shelf over the doors.
2. **RUN_ALL red after the team-1 merge (b050162):** `test_vehicle` "both hands forward on the wheel" failed.
   - The vehicle generator put `SOCKET_SteeringWheel` at x = 0, **0.35 m behind** the driver seat (lane-5 formula, 842f0fe).
   - It did no harm until L11 activated the steering hand IK; then the hands were pulled back past the hips.
   - The five other profile cars had no steering socket at all.

## What changed
| Area | Files | What |
|---|---|---|
| Greenhouse | `vehicles/body_hero.py`, `vehicles/profiles.py` | Side glass runs from the body's top edge (2 cm inboard, 2.5 cm dipped) up to the greenhouse outline. Pillars are thin shells lying on the glass, not tubes: A and C in paint, B in trim. Black belt seal and window frame (trim). The van splits its side at `glass_y_max`: glass in front, painted cargo side behind. The old roof-width side windows and the cabin mirror boxes are gone. |
| Shading | `body_hero.side_glass` | The side panels have their own top vertices, not welded to the smooth roof rings. Welded, the van's opaque cargo side bent its top-rear corner normal by 58°, which showed as a dark smear in the engine (capture 06, first run). Now ≤ 5.3°. |
| Glass | `vehicles/interior.py` | Glass alpha 0.34 → 0.5: it reads as tinted glass, not as a hole. `test_vehicle_fleet` still requires alpha < 0.6. |
| Steering socket | `vehicles/profiles.py` | `SOCKET_SteeringWheel` = rim centre of the wheel the interior draws (`interior.wheel_frame(seat)[0]`): driver's x, 0.404 m forward, 0.407 m up. Name and contract unchanged. |
| Sedan | `Blender/Source/Vehicles/VH_Sedan_01`, `Assets/Vehicles/VH_Sedan_01` | Rebuilt with `build-vehicles --only VH_Sedan_01`. The committed blend was already a profile build: the rebuild differs only in Cabin, Frame and the socket. |
| Assets | 6 cars: sedan, police, NY taxi, muscle, pickup, van | Rebuilt; `uwp export --profile gate` **PASS 6/6**, 0 errors. The two Draco/MeshOptimizer lines are environment noise. |
| Tests | `test_vehicle_greenhouse.gd` (new), `test_vehicle_fleet.gd` | Covered below. |
| Capture | `Tests/tools/capture_vehicle_greenhouse.gd` (new) | LA street at 15:00, traffic suspended, 7 shots, sedan included. |
| Docs | `Docs/PIPELINE_VEHICLES.md` | Names the real sedan generator; warns against `build-vehicles` without `--only`. |

**Tests in detail:**
- `test_vehicle_greenhouse.gd` (new) runs on the imported models of all 6 cars:
  1. glass-to-body gap < 7 cm;
  2. pillars within 4.5 cm of the glass;
  3. side panels shade flat (vertex-normal spread < 20°).
- `test_vehicle_fleet.gd`:
  - steering rim centre in front of the driver (forward 0.25–0.60 m, |side| < 5 cm, up 0.25–0.60 m);
  - the sedan joins the fleet loop.
- Sabotage modes, debug builds only, in `UW_VEH_SABOTAGE`:
  - `greenhouse`: old glass and pillar positions plus bent normals;
  - `steer`: the old socket position.

## Evidence
| Run | Result |
|---|---|
| `test_vehicle_greenhouse` | **PASS, 37 checks** (6 cars × 6 + fleet size). Worst gap 0.020 m; worst pillar 0.037 m (pickup); normal spread ≤ 5.3° (van) |
| `UW_VEH_SABOTAGE=greenhouse` | **FAIL (18)** = 6 × 3, as designed |
| New greenhouse test on the **old assets** (b050162 worktree) | **FAIL (17)**: gap 0.167–0.258 m, pillars 0.051–3.8 m off, normal spread 109.5° |
| `test_vehicle_fleet` | **PASS, 61 checks**: sedan rim forward 0.40, side 0.00, up 0.41 m |
| `UW_VEH_SABOTAGE=steer` / `=radius` | **FAIL (6)** / **FAIL (12)**, as designed |
| New fleet test on the **old assets** | **FAIL (6)**: sedan socket forward −0.35, side −0.42; the 5 others have no socket |
| `test_vehicle` (failed at b050162) | **PASS, 115 checks**. Hands 0.404 m forward, 0.407 m up, each 0.180 m from the rim centre |
| `test_vehicle_kerb`, `test_hand_ik`, `test_sit_clips` | PASS |
| Cycles before/after | `Docs/Reports/renders_gpu/T-VEH-06/cycles_before_after_<car>.jpg`. Blender Cycles CPU, 24 spp, **not the game**. "Before" = b050162 (sedan) or the last commit before T-VEH-06. "After" = the final blends |
| In-engine | `Docs/Reports/renders_gpu/T-VEH-06/0[1-7]_*_fwdplus_lavapipe.jpg`. Forward Plus / Vulkan on **lavapipe (CPU), no GPU**. Command: `UW_CAPTURE_DIR=… Tools/godot_phase8_capture.sh --renderer fwdplus --res 1920x1080 --script res://Tests/tools/capture_vehicle_greenhouse.gd` |
| Full gate on a fresh worktree | see the journal entry |

## Looked at (honest)
- **Fixed:**
  - No car reads as a roll cage any more.
  - The A pillars lie flat in the body colour; the B pillar is a black post.
  - The side glass sits on the doors, with no shelf.
  - The police two-tone and the taxi read as cars from the third-person distance.
  - The van's dark corner smear (first capture) is gone after the normals fix.
- **Still weak:** all 6 cars stay **blockout quality**:
  - creases and dark patches at the rear wheel arches;
  - a flat plate roof;
  - cube headrests;
  - a thin rod for the pickup's A pillar.
- **The van:** has no bulkhead behind the seats. Through the cab glass you see the inside of the far cargo side as a white wall.
- **Self-score:** about 3/5. Not reviewed independently, **not PRODUCTION-READY**.

## Open / requests
- **REQ to L11/L13:** `Docs/Handoffs/REQ_L11_STEERING_HANDS.md`.
  - Since the socket fix the hands sit on the rim, but **crossed**: the left hand is on the driver's right.
  - `hand_ik.gd` uses world X and swaps left and right.
  - C5 has not patched it and has not added a failing check to the gate.
- **REQ to the Regie (catalogue, C5 may only add lines):**
  - In `Config/Content/catalog.json`, change `VH_Sedan_01.generator` from `build-vehicle Config/Vehicles/VH_Sedan_01.json` to `build-vehicles --only VH_Sedan_01`.
  - Reason: the legacy command would rebuild the sedan without an interior or steering socket.
  - Until then the vehicle tests add the sedan by id.
- **Possible next C5 work:**
  - van bulkhead;
  - rear wheel-arch crease;
  - roof crown;
  - an independent art review on a GPU.
