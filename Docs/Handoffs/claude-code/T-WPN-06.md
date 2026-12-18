# Handoff T-WPN-06 – all ten weapons playable (C2/C4)

**Branch:** `agents/claude-code` · commits a35516f (work), d978328 (merge into the team-1 state), e2ec6d1 (uid) · **Report (DE):** `Docs/Reports/BERICHT_T-WPN-06.md`

## What changed
| Area | Files | What it does |
|---|---|---|
| Inventory | `Scripts/combat/player_weapon_controller.gd` | Inventory per weapon `{ammo, reserve}`, `give/take/select/cycle/select_slot`, 0.3 s draw, no switching in vehicles, `to_save/from_save` |
| Firing | `Scripts/combat/weapon.gd` | Pellets loop (shotgun), `_swing` (melee, 3 rays), `_throw`; `strip_collision()` shared by held + thrown models. team-1's `UW_WEAPON_SABOTAGE=ucx/lookup/clips` and `hit_bone_name` are kept |
| Thrown weapons | `Scripts/combat/thrown_explosive.gd`, `Scripts/combat/explosion.gd` (new) | Grenade with fuse, molotov with impact break; blast falloff, world line of sight, vehicles, FireZone |
| Weapon data | `Scripts/combat/weapon_data.gd`, `Scripts/game/combat_db.gd` | `weapon_class`, `pellets`, `blast_radius`, `burn_dps`, `slot()` |
| Input | `Scripts/tools/setup_input_map.gd`, `project.godot` (regenerated) | `weapon_next/prev`, `weapon_slot_1..7`; rebindable in `Scripts/ui/uw_settings.gd` |
| HUD | `Scripts/ui/hud.gd` | Weapon name above the ammo counter |
| Save | `Scripts/world/world_root.gd` | Save key `weapons` |
| Audio | `Scripts/audio/audio_director.gd` | Melee hit sound |

## Evidence
| Run | Result |
|---|---|
| `Tests/test_weapon_arsenal.gd` | 47/47 PASS |
| `UW_ARSENAL_SABOTAGE=1` | FAIL (4) |
| After the merge with team-1: test_weapon, test_ragdoll, test_combat_db, test_hud | PASS |
| After the merge with team-1: `UW_WEAPON_SABOTAGE=ucx` / `lookup` / `clips` | FAIL (1) / (3) / (3), unchanged |
| Before the merge, on the 2026-12-11 base: test_ai, test_save, test_player_controller, test_audio, test_world_audio, test_mission, test_playthrough, test_respawn | PASS |

**Full gate on a fresh worktree:** see journal entry (filled in after the run).

## Open, honest
- In play the player still owns only the pistol. Pickups, the shop and drops follow in T-WPN-07.
- Clips for long guns, melee and throwing are missing (E-3). Nobody has listened to the sounds.
- Shotgun balance is DRAFT: 15.6 damage at 10 m.
- Weapon loss on death or arrest is an owner decision.
