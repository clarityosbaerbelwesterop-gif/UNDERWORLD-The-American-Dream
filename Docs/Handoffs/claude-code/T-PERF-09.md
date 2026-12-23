# T-PERF-09 – levels of detail of the characters · PARTIAL

- **Bug:** the LODs of all 27 characters were baked with their armature applied and then exported without a skin. Beyond 15 m every person was a stiff doll in the rest pose, and because the full model had lost its end range in the importer, both were drawn on top of each other: 27,265 triangles at 50 m for a body that has 22,698.
- `generate.py` bakes LODs without the armature and binds them again. `uw_lod_post_import.gd` (both copies identical) carries the range of the split node to the skinned mesh.
- All 27 characters exported again (`--profile gate`, 0 errors, 0 warnings). Now 5,448 triangles at 50 m on average, and people walk at any distance.
- `test_character_lods` 5 checks: 3 FAIL on the old files (675 stiff, 702 drawn twice), PASS now, `UW_LOD_SABOTAGE=1` FAIL (2).

## Stale pictures of older models (T-PERF-08)
- The full gate on 30df7b93 failed in `test_texture_import`: 773 of 700 MiB. A checkout that is updated keeps the pictures unpacked from the previous version of a model, and Godot exports them. The import plugin now removes them, and also the own copies of pictures that became shared later. Same worktree: 773 → 583 MiB. New check in the test.

## Open
- No frame rate measured on a real graphics card.
