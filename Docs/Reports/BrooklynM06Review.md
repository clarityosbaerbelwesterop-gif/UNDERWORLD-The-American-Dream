# Brooklyn M06 completion — 2026-12-20

Scope: from a staged Brooklyn arrival save to the next visible story marker. This deliberately does not repeat the preceding L.A. getaway/flight and makes no claim about the earlier Raid fight, the Ozzie subtitle tail, completion of M07, rendering quality or a cold import/build.

The original M06 logline and Jason subtitle dictated an amount in euros even though the game carries the player's actual dollar balance into Brooklyn. The copy-only correction leaves the existing balance and mission logic alone; the live subtitle now reads “A mattress and a window on the elevated line. Welcome to New York.” No matching voice cue was found in the repository at the base revision.

Use pinned Godot 4.7.2 and an already hydrated project. From the repository root, set `GODOT` to the Godot executable path and run:

```bash
fixture="$(mktemp -d)"
mkdir -p "$fixture/saves"
export UW_SAVE_DIR="$fixture/saves" UW_RNG_SEED=2
export XDG_DATA_HOME="$fixture/data" XDG_CONFIG_HOME="$fixture/config" XDG_CACHE_HOME="$fixture/cache"
timeout 200 "$GODOT" --headless --fixed-fps 60 --path GodotProject \
  --script res://Tests/manual/m06_completion.gd
```

The test seeds only the arrival save. It then uses mapped inputs to walk to the live M06 marker, enter the landlord area, wait for the real dialogue and camera handback, and follow the street grid to Ozzie's garage. It checks the gameplay camera, restored input, saved M06, the unchanged $4,500 fixture balance and the M07 marker after the game's completion delay. The isolated test intentionally remains outside automatic CI discovery.

Result: 17 checks passed, exit 0, no engine/script errors (Godot 4.7.2, seed 2, cached project).
