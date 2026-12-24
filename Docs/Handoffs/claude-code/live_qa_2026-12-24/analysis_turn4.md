# Analysis of live turn 4 (12 findings)

Source: `/tmp/claude-0/gate_a` = b2eaa57c, paths relative to `GodotProject/`. Track working copies in `/tmp/claude-0/wt/*` were read, not run. No Godot, no tests, no repo edits.
LIVE+CODE = live reproduziert und Ursache im Code belegt. LIVE+GUESS = live reproduziert, Ursache codebasiert vermutet.

| Finding | Severity | Pictures | Cause | Status | Track |
|---|---|---|---|---|---|
| F-4-2 dead sedan | blocker | show it | crash damage 40 HP per m/s over 3 m/s, wreck has no engine and no sign | LIVE+GUESS (health not visible) | T-VEH-09 |
| F-4-3 crate stuck | blocker | show it | nothing calls unload(), a wrecked carrier does not fail the mission | LIVE+CODE | T-MIS-09 ends the soft lock by failing the mission; taking the crate off is NEW |
| F-4-4 officer kills at 1 star | major | show it | arrest logic is off while a story mission runs | LIVE+CODE | NEW |
| F-4-5 death in The Route | major | show it | no WASTED in story, step 1 has no checkpoint, stars not reset | LIVE+CODE | T-MIS-10 |
| F-4-7 dead in 2.3 s | major | death and missing feedback yes, overlap unclear | 25 / 18.75 per hit, no limit of shooters, no hit feedback | LIVE+CODE | NEW |
| F-4-10 Dead Drop silent | major | measured | menu theme fades out, bed and score never follow; exact break not found | LIVE+GUESS | NEW |
| F-4-6 floating pistol | minor | show it | weapon on a fixed node, not on the hand | LIVE+CODE | already fixed on the head (T-ANIM-03), live check due |
| F-4-9 red text stays | minor | show it | nothing clears fail_label | LIVE+CODE | T-MIS-10 |
| F-4-12 lx=0.16 ignored | minor | show it | input deadzone 0.2 | LIVE+CODE | T-VEH-08, but its copy still has 0.2 |
| F-4-8 aiming | minor | contradict the acceleration | turn rate is constant; no curve and no aim help exist | LIVE+GUESS | NEW |
| F-4-11 [F] hint | cosmetic | show it | device guessed anew from the pad list | LIVE+CODE | context: T-MIS-09, device memory NEW |
| F-4-1 "Evening." | cosmetic | show it | greetings have no time of day | LIVE+CODE | NEW (same as F-1-2) |

## Shared causes
- F-4-2 + F-4-3: silent wreck plus crate tied to it = soft lock.
- F-4-4 + F-4-5: `Scripts/world/respawn_system.gd:76` returns while a story runs, so neither arrest nor WASTED exists there.
- F-4-5 + F-4-9: failure and retry flow. F-4-7 + F-4-8: fairness of the gunfight.

## Key places
- F-4-2: `Scripts/vehicle/vehicle.gd:268, 313, 434-444`; `CarFire.update` only at `:415`, not for crashes. `:494` get_enter_distance does not ask for a wreck.
- F-4-3: `Scripts/mission/carried_item.gd:54, 82, 97`; `Scripts/mission/mission_manager.gd:389, 642-661`.
- F-4-4: `respawn_system.gd:68-86`, `Scripts/world/wanted_system.gd:26, 323-335`, `Scripts/ai/npc_controller.gd:503-509`.
- F-4-5: `mission_manager.gd:45, 165, 708`; `Data/Missions/CH1_World_LA.json` (M02).
- F-4-7: hits 100, 75, 56.25, 31.25, 12.5, 0 = body 25 and limb 18.75 in turn. `npc_controller.gd:505-621`, `Scripts/ui/hud.gd:260`.
- F-4-10: `Scripts/audio/audio_director.gd:579, 768, 789, 867`, `Scripts/world/world_audio.gd:54-61`, `Scripts/ui/main_menu.gd:194-196`. Per second around 19:20: menu -33, then -45, -61, -75, -92, then digital zero. The 9-26 s street one-shots are never heard either; only sounds at the player's own actions (-48) and guns (-23 to -30).
- F-4-12: `Scripts/tools/setup_input_map.gd:7`. F-4-11: `Scripts/ui/control_hints.gd:24`. F-4-9: `hud.gd:389-392`. F-4-8: `Scripts/player/camera_rig.gd:143`. F-4-1: `Data/World/barks.json:31-34`, `Scripts/world/bark_system.gd:45, 114`.

## Corrections
- F-4-8: no acceleration. 690 ms = about 71 deg expected, about 68 measured; 170 ms = about 17 expected, about 12 measured. The picture moves unevenly in pixels because of perspective.
- F-4-10: the menu before it had sound; the silence starts when Dead Drop loads.
- F-4-7: two gunmen inside each other is not proven, one may stand behind the other. The fall from 24 to 1 was not readable.
- F-4-2: the last contact was not seen.

## Not verified
Real health of the sedan (a sleeping body is an open alternative); the exact line that breaks the sound; whether any track branch fixes the live picture; T-MIS-10 clearing the stars.
