# T-MIS-09 – Missions say the next step, hints only when they work, Jason carries a crate · DONE on this branch, look not verified on a real GPU, not played by a human

**What the player gets**
- **The Route and every other delivery say the step he is at.** Crate in his hands: "Carry the crate to the marked vehicle." At the door: "Load the crate and get in. [F / Y]". In the car: the old line and the marker on the goal. Got out again: "Get back in. The crate is loaded." At the goal on foot: "This has to arrive in a vehicle. Bring the crate to the marked one." Marker, ring of light, minimap and route follow the step.
- **A vehicle stands at the pickup:** a pickup truck 5 m from the stash in the Harbor (the nearest one used to be 50 m away), a sedan in Brooklyn (M07). Any other car still works.
- A car that is wrecked with the crate in it ends the attempt ("Cargo vehicle lost"); it used to leave the mission without an end.
- **"Get in" only with a door he can open now, "Interact" only with the thing in reach, "Get out" only while the car stands.** Same test as the button.
- **The crate is in front of him, both hands on it**, standing, walking and turning. No gun, no aiming, no sprint while he holds it (2.6 m/s); the gun he had out comes back. He lifts it, he puts it through the door, then he gets in. The money bag of the bank job hangs on his back, he can fight with it.

**How**
- `Scripts/mission/mission_guide.gd` (new): the step from the real state. `MissionManager.objective_line()` and `guide_target()` feed both HUDs, the minimap, the city map and the ring. `objective_text()` is still the line of the data, the conditions of the objectives are unchanged. Any objective with `package: true` has it.
- `PlayerController.enterable_vehicle()` and `MissionManager.interactable_in_reach()` are asked by the button and by the hint.
- Cause of the crate at his side: it followed the body of the player, which never turns; only his visual does. Now `HandIK` mode `crate` puts the crate on his chest and the palms on the crate in the same step after the animation.
- Data: set cars `Car_Stash`, `Car_Brick` (no `mission_car` flag, saves stay valid), `"worn": true` for the bag.

**Proof**
- `test_delivery_guidance` 65 checks: The Route and M07 with real input from the pickup to the buyer, on foot at the goal, without a vehicle, out and in again. Red before: 9.
- `test_crate_carry` 65 checks: palm to wood 28 mm from the bone point, which is the thickness of the hand; never nearer than 46 mm to the line of the thigh bone. Red before: 27.
- Negative controls: `UW_GUIDE_SABOTAGE=mute`, `UW_HINT_SABOTAGE=always`, `UW_CARRY_SABOTAGE=side|gun|pop`, all red.
- Changed checks, because the behaviour changed: `test_control_hints` stands him at the door and at a thing in reach; `test_mission` waits for the lift; `test_carry_clips` awaits three tests that never ran (6 → 14 checks).
- Pictures (software renderer): `Tests/tools/capture_carry.gd`.

**Not claimed / open**
- PROPOSED for the owner: accept the delivery on foot as well. All new lines are DRAFT.
- No bending down at the pickup, no door in his hand while loading; he still vanishes when he gets in (B-011).
- Already red before this work and still red: `test_la_story_raid`, `test_story_ny_return` (2), `test_gps` (1, the dialogue camera in Brooklyn).
