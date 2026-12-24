# Analysis of live turn 2 (17 findings)

Source: `/tmp/claude-0/gate_a` = b2eaa57c, paths relative to `GodotProject/`. Compared by reading with head ae6fdb86 and the worktrees `/tmp/claude-0/wt/{cam,drive,traffic,route,dmg,flow}` (18:36). Reading only: no Godot, no tests, no repo edits. All listed evidence pictures opened, plus frames from 5 clips.

LIVE+CODE = live reproduziert und Ursache im Code belegt. LIVE+GUESS = live reproduziert, Ursache codebasiert vermutet.

## Most urgent: F-2-15 is real and no worktree fixes it
- `Scripts/world/traffic_system.gd:332` drives every traffic car with `set_controls()`; `Scripts/vehicle/vehicle.gd:262-264` then sets `control_override = true` for good.
- Taking the car: `traffic_system.gd:86-93` only drops it from the list. `Vehicle.enter()` (`vehicle.gd:544-560`) resets nothing. `:272-273` keeps the last AI pedals, `:688` ignores Y.
- The path has no condition, so by the code EVERY car taken from running traffic is affected, also police cruisers (`wanted_system.gd:236-240, 275`). Live: 1 of 1.
- `control_override = false` exists in race_job.gd (and car_arrival.gd at head), nowhere on the take-over path, in all six worktrees.
- T-MIS-09 will make it more visible: MissionGuide.usable() accepts a standing traffic car at a red light for "load it".

## Groups
| Cause | Findings | Status | Track |
|---|---|---|---|
| AI controls stay on after the player takes a car | 15, 14 (rolls on) | LIVE+CODE | NEW |
| A moving car can be entered | 14 | LIVE+CODE | NEW, same task |
| Silent contact damage, restart without fade or input lock | 5 | LIVE+CODE (exact hit sum not measured) | NEW; board names T-VEH-09 / T-MIS-10, no fix in wt/dmg yet |
| Crate placed by the player ROOT, which never turns | 12, 14 (crate place) | LIVE+CODE | T-MIS-09, in its branch |
| Hints from the objective kind only | 13, 10 | LIVE+CODE | T-MIS-09; the "(M)" line is still open |
| LA has no mission resume | 16 | LIVE+CODE | NEW, T-MIS-10 on the board |
| Goal accepts Jason on foot, old text never cleared | 9 | LIVE+CODE | NEW |
| Traffic rays start 2.6 m ahead, only +-0.7 m wide | 2, 8 | LIVE+GUESS | T-OW-23 |
| Standing traffic | 4, 11 | evidence unclear | T-OW-23 |
| Dialogue picture | 7 | label, sky LIVE+CODE; pipe guess | label solved at head by WorldMarker.quiet, rest NEW |
| Hard sky switch | 1-6, 7 (sky) | LIVE+CODE | NEW |
| Vehicle camera without collision | 1-11 | LIVE+CODE | T-CAM-01 |
| City map | 2-6 | LIVE+CODE | NEW |
| Car stuck in the yard | 2-1 | LIVE+GUESS (low pallet) | NEW |

## Corrections to the player's report
- F-2-5: the trigger "still held" did not fire the pistol. It is semi-automatic (`weapon.gd:300`, fire_mode 0). The input log has a new command with rt=0.7 (logged 18:07:51) after the restart; the delayed picture hid the restart. Still a design fault: gas and fire share RT and nothing locks the input.
- F-2-14: a person in pink runs off beside the car, and the door stands open for some seconds. So the driver IS put out, but he appears beside the car at once; nobody is pulled out.
- F-2-4: the blue sedan stands at the stop line of the junction. Red lasts 15 s of a 26 s cycle (`world_layout.gd:107-114`). 11-13 s fit a normal red light. Only its place (half over the middle line, side by side) is bad.
- F-2-11: Jason stands at its nose or front fender in every picture that shows the car. Traffic always waits for people (`traffic_system.gd:356-358`). The 40 s without him are not in the pictures.
- F-2-9: the marker is about 10 m from the goal centre; it appears 4 s after the end and Jason had run up to it.
- F-2-7: the sky jump in the talk is the midday to golden switch at 17:18 = same cause as F-1-6.

## Not verified
Impact values in F-2-5, first contact in F-2-8 (only a before and an after picture), the obstacle in F-2-1, whether the railing has collision, whether the track branches fix the live picture.
