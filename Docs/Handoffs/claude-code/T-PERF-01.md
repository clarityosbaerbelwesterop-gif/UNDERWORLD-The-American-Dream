# Handoff T-PERF-01 – benchmark mode `--uw-bench` (C1/C12)

**Branch:** `agents/claude-code` · commit 64001c4, plus the final commit named in the journal · **Owner:** Claude Code (C1 capture/benchmark, C9 `game_boot.gd`)

## Why
FPS from this container mean nothing: there is no GPU, and lavapipe renders Vulkan on the CPU. The owner, or anyone with a graphics card, needs one command that drives a fixed route and writes avg FPS, 1 % low and the hardware into a file they can send back.

## What changed
| Area | Files | What it does |
|---|---|---|
| Benchmark | `GodotProject/Scripts/tools/perf_bench.gd` (`class_name PerfBench`) | Loads `LA_World.tscn` with traffic and pedestrians on and VSync off (`max_fps` 0). Hides the player and drives its own chase camera (3.2 m high, 70° FOV) at 16 m/s around the road-grid loop (3,6)→(3,2)→(7,2)→(7,6)→(3,6). Two segments of 60 s each: `la_day_drive` (12:00, dry) and `la_night_rain_drive` (21:30, heavy rain, wet streets). The first 3 s of each segment are not measured; hitches in them are counted in `warmup_hitches` |
| Numbers | same | Per segment and overall: frames, seconds, `avg_fps`, `low1_fps`, `low01_fps` (1000 ÷ mean of the slowest 1 % / 0.1 % frames), p50/p95/p99 frame time (nearest rank), max, hitches over 50 ms, average draw calls and primitives, video memory, traffic cars and pedestrians. The definition text is written into the file |
| Hardware | same, `hardware()` | GPU name, vendor, API, device type, driver, CPU, threads, RAM, OS, engine version, debug/release |
| Output | same | `bench_<stamp>.json`: `--uw-bench-out=<dir>` if given, else next to the executable if writable, else `user://bench/`. One line on stdout: `[UW_BENCH] gpu=… avg_fps=… low1_fps=… p99_ms=… frames=… -> <path>`. The game quits when done |
| Entry | `GodotProject/Scripts/game/game_boot.gd` | `-- --uw-bench` on the command line starts the benchmark instead of the menu |
| Video helper | `GodotProject/Tests/tools/record_bench_drive.gd` | The same drive under Movie Maker (`UW_BENCH_SECS`, `UW_CAPTURE_DIR`) for a drive video |

## How to run it on a GPU PC
```bash
./Underworld.x86_64 -- --uw-bench                       # exported Linux build (Tools/build/build_linux.sh)
godot --path GodotProject -- --uw-bench                 # from the repo with Godot 4.7.2
godot --path GodotProject --resolution 2560x1440 -- --uw-bench --uw-bench-secs=30 --uw-bench-out=/tmp
```
Engine arguments go before `--`, benchmark arguments after it. The German instructions for Bärbel are in `Docs/Reports/BERICHT_GPU_ABNAHME.md` §5.

## Evidence
| Run | Result |
|---|---|
| `Tests/test_perf_bench.gd` (new) | PASS. Stats on a fixed frame set (198 × 10 ms + 40 + 80 ms: avg 95.2, 1 % low 16.7, 0.1 % low 12.5, p50 10, p99 10, max 80, 1 hitch); percentiles sort before ranking; empty and one-frame input; the `--uw-bench` switch; a real 2 × 1.5 s run under `--fixed-fps 60` (89–92 frames per segment, own camera current, camera moved > 10 m, JSON keys, both segments, 1 % low ≤ avg, definition text) |
| `UW_BENCH_SABOTAGE=low` | FAIL (4): 1 % low taken from the fastest frames |
| `UW_BENCH_SABOTAGE=warmup` | FAIL (2): warm-up frames measured |
| Mistake found while writing the test | My first expectation for p99 was 40 ms; nearest rank over 200 frames gives the 198th frame = 10 ms. The test was wrong, not the code, and was fixed |
| Headless sample here | gpu="" at 64×64, avg 136.8: shows that the file is written, **not a performance number** |

## Open, honest
- **No real FPS yet.** The first real number comes from Bärbel's GPU PC (bug #2 in the GPU report).
- The route covers 4 of the 9 loaded LA cells and drives only; aiming, shooting and explosions are not in the benchmark.
- `video_mem_mb` on lavapipe reads 1.6 GB; whether a real GPU reports the same is exactly what the first run must show (bug #7).
- No independent review.
