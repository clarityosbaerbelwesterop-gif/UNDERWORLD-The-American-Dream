# Brooklyn transition QA — 2026-12-18

Tested gameplay revision: `55e3e346b80c1c11f33ab21dac85c27c34eb2ea2`; Godot 4.7.2, headless using cached project assets. The runner was staged once, at the three-star in-car checkpoint of The Raid with the post–Dead Drop fixture. No teleport, save injection, direct vehicle control, or mission completion callback was used after that checkpoint.

- In one game process, mapped inputs completed the chase (195.68 m; wanted stars reached zero), left the car, walked about 302 m to the Wings marker, boarded the plane, and flew to Brooklyn.
- Verified on arrival: M06 marker active; on-foot camera and movement working; $4,500 and all five L.A. story flags saved. Process exited 0 with no Godot engine or script errors.
- Not verified: finishing the first fight and reaching the car without staging, completing M06, visual quality, or a full shipping build. In separate mortal-driver fight probes, normal aiming and firing worked and defeated one NPC, but the scripted driver died before clearing the fight. That is a driver limitation in those runs, not proof the mission cannot be completed.
- The later facade runner change `348548335c5719224b23495ab3f8353ef059d5e6` only changes Python interpreter selection for the facade test. Its 33 assertions passed locally with the Blender shim fallback. The three Blender prop exports and shared CI remain open; this report is not a merge approval.

## M06 activation follow-up

Godot 4.7.2, fixed 60 FPS, seed 2, gameplay revision `2902eb58214ee8e3575de0346eb5cb19126f4049`. Isolated checkout overlay with existing cached assets, no additional LFS download. The first through-run repeated the successful escape, Wings flight, Brooklyn load and save transfer, but the scripted approach did not trigger M06 after an extra forward-movement check. A standalone NY scene probe with a prepared save passed four checks, including physically walking into the actual M06 trigger and receiving its first objective, “Pay the landlord for the room.” The standalone probe did not call a mission start callback.

The second through-run walked directly from Brooklyn's arrival point to the visible marker and stopped sending movement input when the mission activated. The same process completed the 195.68 m getaway, cleared all wanted stars, flew to Brooklyn, retained $4,500 and all five L.A. story flags, and entered the first M06 objective through mapped walking input. All eight scripted assertions passed, exit 0, with no engine or script errors. The test only staged the checkpoint before the chase; no direct gameplay writes, teleporting or scripted mission calls after that boundary. The first-fight segment and finishing M06 are still outside this pass. This does not certify fresh imports, visuals or the integrated team build.

### Reproduce the opt-in probe

Use an already hydrated checkout and pinned Godot 4.7.2. Run from the repository root with a fresh temporary save directory, not a real profile. Set `GODOT` to the Godot executable path.

```bash
fixture="$(mktemp -d)"
export UW_SAVE_DIR="$fixture/saves" UW_RNG_SEED=2
export XDG_DATA_HOME="$fixture/data" XDG_CONFIG_HOME="$fixture/config" XDG_CACHE_HOME="$fixture/cache"
python3 - <<'PY_SAVE'
import hashlib, json, os
from pathlib import Path
p = json.dumps({
    "kind": "world_la", "cash": 4500,
    "story": ["M00_Arrival", "M02_TheRoute", "M01_DeadDrop"],
}, separators=(",", ":"))
save = Path(os.environ["UW_SAVE_DIR"])
save.mkdir(parents=True, exist_ok=False)
(save / "world_la.json").write_text(json.dumps({
    "format": "UW_SAVE", "version": 1, "payload": p,
    "checksum": hashlib.sha256(p.encode()).hexdigest(),
}))
PY_SAVE
timeout 240 "$GODOT" --headless --fixed-fps 60 --path GodotProject \
  --script res://Tests/manual/checkpoint_to_m06.gd
```

Look for the three Brooklyn assertions, including the first objective, and `WINGS_RESULT passed=true`; exit 0 is required.
