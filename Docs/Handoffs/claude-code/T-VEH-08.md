# Handoff T-VEH-08 – cars go where the player points them, with keys, browser pad and stick

**Working copy:** `wt-drive` from `ae6fdb86` · **Owner:** Claude Code
**Live QA, 2026-12-24:** "With digital controller input, precise steering is hard, especially at low speed. Investigate the steering curve, input smoothing and reversing."

## What was wrong
The vehicle physics are not the problem: the same car driven with a proportional stick keeps its lane within 7 cm. The player's input path was:
1. **A key was a hammer.** Full deflection asked for the whole lock and the wheel ran there at 140 °/s. A tap of 0.1 s at 12 m/s turned the car 6°.
2. **Full deflection was far beyond the tyres.** 28° of lock at 12 m/s, 19° at 20 m/s; a key held for 1.5 s at 20 m/s spun the car.
3. **The brake key became the reverse gear 0.2 s after the stop** and kept accelerating to 6.3 m/s in 4 s. The gas key did not brake a car rolling backwards, it only pushed against it.
4. The browser stream sends its keys as a stick at full deflection, so it had the same fault. Its mapping (`pad.js` → `pad.gd` → joypad events) adds nothing to it: same driver, same numbers.

## What the player gets now
- **Keys and browser pad:** a tap is a small correction (0.1 s at 12 m/s = 0.4°), a held key winds on to the lock the car can use at that speed. Let go: straight again within 0.25 s. The other key crosses the middle faster than it winds on. While parking (up to 2 m/s) the wheel goes round quickly.
- **Real stick:** direct and proportional, no smoothing. Full deflection is a little more than what a key gets. Dead zone 0.2 as before (rescaled, so it starts at zero).
- Stick or key is read from the values: in-between values = stick; two jumps from 0 to full in a row = key.
- **Gas and brake keys** start part-way at walking pace and reach the floor within 0.3 to 0.6 s. With both feet off below 6 m/s the car settles instead of rolling on.
- **Reverse:** hold the brake: brake, stand 0.35 s, back up at up to 3 m/s; after 1.5 s it slowly gets faster (8 m/s at most). Pressed at a standstill it backs up at once. The gas key while rolling backwards brakes first, then pulls away forwards.
- In a slide the wheels may turn as much further as the car is sideways, so it can be caught.
- **Own data sheets** for muscle car, taxi, police car, pickup and van (`Data/Vehicles/*.tres`): 10 m/s after 2.8 / 2.9 / 2.9 / 3.2 / 3.7 s; heading after 0.8 s of key at 12 m/s 13.3 / 11.1 / 12.8 / 10.2 / 8.7°. Brakes scale with the mass, so all stop like the sedan.

Traffic, racers, police and scripted cars use `set_controls()` as before: no shaping, old lock table. They do get the new weights and engine forces of the data sheets.

## Proof: `GodotProject/Tests/test_drive_feel.gd`
A modelled human drives the real `Vehicle` on flat ground. He may only press or release real input, sees the car 0.15 s late, decides every 0.18 s and looks about a second ahead. The browser variant feeds the stream's own `pad.gd` with the 8-byte packets of `pad.js`.
Widest miss · rms · how often the wheel changes sides (three-point turn: legs):

| Course (sedan) | keys before | keys after | stick before | stick after |
|---|---|---|---|---|
| lane 150 m, 5 m/s | 0.78 · 0.34 · 41 | 0.15 · 0.09 · 6 | 0.01 · 0.01 · 1 | 0.01 · 0.01 · 1 |
| lane, 10 m/s | 2.51 · 1.22 · 21 | 0.31 · 0.15 · 2 | 0.04 · 0.03 · 0 | 0.02 · 0.02 · 0 |
| lane, 20 m/s | 1.44 · 0.67 · 17 | 0.56 · 0.35 · 1 | 0.07 · 0.04 · 0 | 0.08 · 0.02 · 0 |
| lane change, 12 m/s | 2.72 · 1.02 · 10 | 0.32 · 0.11 · 7 | 0.19 · 0.07 · 1 | 0.19 · 0.07 · 1 |
| bend r 50 m, 12 m/s | 2.09 · 0.98 · 11 | 0.69 · 0.34 · 8 | 0.22 · 0.10 · 0 | 0.23 · 0.11 · 0 |
| 90° corner | 1.41 · 0.58 · 7 | 0.98 · 0.37 · 5 | 0.45 · 0.20 · 0 | 0.44 · 0.19 · 0 |
| slalom, 9 m/s | 2.04 · 0.90 · 18 | 0.56 · 0.28 · 17 | 0.36 · 0.14 · 6 | 0.34 · 0.15 · 6 |
| slide, 14 m/s | 2.64 · 1.26 · 14 | 2.04 · 0.65 · 3 | 1.42 · 0.44 · 1 | 1.30 · 0.39 · 1 |
| out of a parking gap | 1.13 · 0.49 · 9 | 1.30 · 0.58 · 2 | 0.57 · 0.26 · 2 | 0.65 · 0.29 · 2 |
| reverse 15 m | 0.13 · 0.10 · 0 | 0.13 · 0.10 · 0 | 0.12 · 0.04 · 0 | 0.12 · 0.04 · 0 |
| reverse round a corner | 0.22 · 0.13 · 0 | 0.31 · 0.19 · 0 | 0.30 · 0.16 · 1 | 0.29 · 0.15 · 1 |
| three-point turn, 9 m | 0 · 0 · 3 | 0 · 0 · 3 | 0 · 0 · 3 | 0 · 0 · 3 |

Lane rows are the worst of three starts. No course touches a parked car. Bounds: a lane is 3.4 m, the sedan 2.1 m, so 0.65 m is what he has on each side.
**Suite 67/0. Negative control `UW_DRIVE_SABOTAGE=raw` (debug builds): 25 FAIL.**

`test_vehicle` changed where the behaviour changed, no threshold was touched: the two steering turns are driven at 5 to 6 m/s (the 20° samples no longer exist at 9 m/s), and the wheel's steering angle is read from its axle (the Euler angle flipped by 180° depending on the wheel's spin).

## Open / not claimed
- **Not driven by a human and not seen on a real GPU.** The driver is a model; the tester has to confirm the feel.
- **Pulling out of a gap and reversing are not more accurate in the measurement**: the disciplined model already managed them on the raw path. What changed there is the pedals (no lurch into reverse, creeping, a firm stop) and a calmer wheel.
- **The motorcycle cannot be ridden in this game**: no scene places it, and its model has two wheels while `Vehicle` needs four. It got no data sheet.
- Browser stream on a keyboard: gas and brake are **O and U**; W and S move the left stick and do nothing in a car. That is a mapping matter of `Tools/build/live/pad.js`, not changed here.
- Full braking is 5.3 m/s², soft for a car. It is shared with the traffic AI and was left alone.
