# Handoff T-WPN-07 – weapon pickups and enemy drops (C4)

**Branch:** `agents/claude-code` · final commit named in the journal · **Owner:** Claude Code (C4: `Scripts/combat/**`, `Scripts/ai/**`, `Data/Weapons/**`; C8: `world_root.gd`; C11: `audio_director.gd`)

## Why
Since T-WPN-06 all 10 weapons work, but in play the player only ever owned the pistol: nothing in the world handed out another gun.

## What changed
| Area | Files | What it does |
|---|---|---|
| Pickup | `GodotProject/Scripts/combat/weapon_pickup.gd` (`class_name WeaponPickup`) | An Area3D on the Player layer (TD-010 layer 2), reach 0.9 m. It shows the real weapon glb from CombatDB, spinning at hip height with a small warm light; the model is not drawn beyond 90 m. Walking onto it on foot adds the weapon with magazine + reserve, or adds magazine + reserve as ammo if the gun is owned. **It never switches the held gun.** An owned melee weapon and an `ammo` pickup for an unowned gun stay lying. A seated player takes nothing (his collision layer is 0 in a car). World pickups come back after `respawn_secs`; drops vanish after `lifetime`. A notice ("Machine pistol" / "Machine pistol +180") goes through `WorldRoot.show_notice` |
| World placement | `GodotProject/Data/Weapons/pickups.json`, `GodotProject/Scripts/combat/pickup_system.gd` (`PickupSystem`) | 12 pickups in LA and 8 in NY. Each entry names a block and a point on that block's sidewalk loop (the loop pedestrians walk), so every pickup lies on a public sidewalk, never inside a building. `WorldRoot._enter_tree` creates the system, like Respawn and WorldAudio, so no world rebuild is needed. Respawn 180–600 s. **Balance is DRAFT** |
| Enemy drops | `GodotProject/Scripts/ai/npc_controller.gd` | An armed NPC drops his weapon where he dies: one magazine, gone after 30 s. The gun in his hand is hidden so it is not there twice. `drops_weapon = false` turns it off for scripted bodies |
| Sound | `GodotProject/Scripts/audio/audio_director.gd` | A pickup plays binding `character.weapon_pickup`, falling back to `SFX_FOL_Pickup_Item`. **Nobody has listened** |

## Evidence
| Run | Result |
|---|---|
| `Tests/test_weapon_pickup.gd` (new) | **PASS, 35 checks** |
| `UW_PICKUP_SABOTAGE=1` | **FAIL (7)**: SMG not added, no respawn, +0 ammo, knife/shotgun/rifle drop not given |
| Existing suites after the change | `test_combat_db` 82, `test_ai` 102, `test_weapon_arsenal` 47, `test_respawn` 16, `test_weapon` 77: all PASS |
| Images | `Docs/Reports/renders_gpu/T-WPN-07/pickups_fwdplus_lavapipe.jpg` (`Tests/tools/capture_pickups.gd`, forward_plus on lavapipe, CPU Vulkan, **no GPU**): SMG pickup on an LA sidewalk by day and at night, and the rifle a killed gunman dropped. Looked at: the SMG reads as a gun at 3 m. At night the warm glow makes a ground spot about 3 m wide, findable but a little large. The drop spins above the body |
| Full gate on a fresh worktree | see the journal entry |

`test_weapon_pickup.gd` covers:
- the test range with the real player: not taken from 3 m; taken on contact; full magazine + reserve; no switch; hidden; back after 2 s; exactly magazine + reserve as ammo the second time;
- the rules: owned knife, rifle ammo without a rifle, seated player, drop lifetime;
- a real `PT_NPC_Gunman` as `enemy_heavy`, killed: he drops the rifle with one magazine where he fell and his hand gun is hidden; walking over the drop gives the rifle; `drops_weapon = false` drops nothing;
- the LA and NY worlds: all entries placed, real weapon ids, every pickup on a sidewalk kerb top inside the district, at least 8 different weapons in LA.

## Open, honest
- No reserve cap yet: every SMG pickup adds 180 rounds. GTA-style caps are a balance decision (DRAFT).
- No shop. A gun shop needs a name and a place in the world. Names are canon, so that is the owner's decision.
- No minimap blip for pickups yet (C9, HUD v2).
- Only stills on lavapipe; no video and no GPU.
- No independent review.
