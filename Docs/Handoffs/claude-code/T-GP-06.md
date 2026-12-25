# T-GP-06 A gunfight the player can read and survive (live QA F-4-7, F-5-1, F-4-8, F-5-3)
Suite `GodotProject/Tests/test_gunfight.gd` (70 checks). Not played by a human, not seen on a real GPU.

## What the player gets
- **He sees, feels and hears a hit.** A crescent with a tip near the edge of the picture shows where the shot came from (top = ahead, bottom = behind), larger
  after a hard hit, gone after 1.2 s. It stays on the shooter while the view turns. A short knock of the camera, a dull hit sound, and below 30 % health a dark border
  that pulses slowly until he is patched up. The middle of the picture stays clear, nothing flashes. (`Scripts/ui/hit_feedback.gd`, `CameraRig.knock`, `AudioDirector._hook_player`)
- **An ambush he can answer.** `Scripts/combat/fair_fire.gd` holds four rules: the first burst of a gunman goes past him; two men aim to hit at once, the others fire past;
  distance and movement spoil the aim for good; from 8 m on one man takes at most 25 % of his health in a second, all together 40 %.
- **Aim help for the gamepad** (`Scripts/player/aim_help.gd`): finer curve while aiming, slower on an armed man, a small one-time pull when he raises the gun. Setting off / standard.
  The mouse is untouched; off gives the exact old turn rate.
- **The grey disc** was a chip of debris: the sheet `T_FX_Chips_4x4` drew 16 discs with pie sectors, and one flying past the lens filled the picture. The generator now draws
  broken pieces, and camera-facing particles fade out from 0.9 to 0.35 m before the lens.
- **A dead man's gun** falls out of his hand and lies on the ground (it was a pickup that hovers at 0.8 m by design; pickups placed in the world still do).

## Numbers (ambush crew read from the level: 3 men, pistols, 12 / 12 / 17 m; 8 seeded runs, open floor, worst case)
| Jason | before: 100 to 0, min / median | after | worst second before / after (one man) |
|---|---|---|---|
| stands in the open | 2.6 s / 4.0 s | 5.7 s / 7.7 s, dies 8 of 8 | 92 (50) / 40 (25) |
| walks sideways | 3.4 s / 10.0 s | 13.0 s / 23.6 s, 6 of 8 dead within 25 s | 87 (69) / 40 (25) |
| behind a wall, up for 1 s in 4 | alive after 25 s | alive after 25 s, no hit while down | 50 (50) / 25 (25) |
| one man at 22 m | 14.3 s / 19.2 s | alive after 25 s, still hit 22 times in 8 runs | 43 (43) / 25 (25) |
| five men at once (new) | not measured | 5.1 s / 7.6 s | - / 40 (25) |

## Negative controls `UW_GUNFIGHT_SABOTAGE` (debug builds) -> failed checks
nowarn 4, nocap 6, nomove 2, crowd 3, nofeedback 14, noend 8, noassist 3, nocurve 1, hang 6. `UW_GUNFIGHT_MEASURE=1` prints only the numbers, `UW_GUNFIGHT_PART=2` skips the ambush.

## Open / not claimed
- The rules 1 to 3 do not hold for the police (`FairFire.POLICE`), on purpose: another strand decides about them. Rule 4 protects Jason from everybody.
- No clip for being hit exists; the body flinch is the old procedural one (RagdollLite). No heartbeat sound at low health (the library has none).
- The pictures (software renderer) show a dead gunman folded into a bundle with his feet partly in the floor. Not touched here, needs a look of its own.
- With "Show HUD" off, the edge and the border are off too.
