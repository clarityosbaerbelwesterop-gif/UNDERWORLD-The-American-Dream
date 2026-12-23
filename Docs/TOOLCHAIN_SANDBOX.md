# Toolchain – Claude Code cloud container, 2026-12-13 (T-CC-ENV) – CURRENT

Claude Code runs in an **Anthropic cloud container** (claude.ai/code), not on the owner's PC. Re-run `Tools/sandbox/bootstrap_cloud.sh --templates` after every container restart (idempotent).

| Tool | Version measured 2026-12-13 | Note |
|---|---|---|
| Godot | `4.7.2.stable.official.ed1daf0bf` | official binary, `/opt/uwtools/bin/godot` → `/workspace/tools/godot` |
| Export templates | 4.7.2.stable Linux + Windows | `~/.local/share/godot/export_templates/4.7.2.stable/` |
| Blender | `5.2.4 LTS` | `bpy==5.2.4` wheel + CLI shim (no `download.blender.org` here) |
| git-lfs | 3.4.1 | – |
| UWP_PYTHON | `/opt/uwtools/venv/bin/python` | **scipy + soundfile were missing** after the restart; the bootstrap installed them |
| Vulkan | Mesa lavapipe (`/opt/lavapipe/lvp_icd.json`) | Forward Plus on the **CPU** |
| Machine | 4 vCPU, 15 GB RAM, **no GPU** (`nvidia-smi` missing, no `/dev/dri`) | – |

**No GPU, and no user computer attached** (Remote Control listed no folders on 2026-12-13). Consequences for C1:
- Every image from this container is `forward_plus-lavapipe`. It shows the look, never the frame rate.
- Real GPU FPS, 1 % lows and driving feel need either a session on the owner's own computer with a GPU (Claude desktop app → Settings → Claude Code → Remote Control, then share the repo folder) or a person playing the exported build.

**Baseline 2026-12-13:** `agents/claude-code` = `43a8ab9` (= `origin/agents/team-1`), fresh worktree, `--import` exit 0, `./Tests/run_all.sh` → **RUN_ALL: PASS**, GAMEPLAY TESTS: PASS, **1922 checks in 42 suites** (same as team-1), tree clean afterwards. Wall time 18 min on 4 vCPU (import 2 min, run_all 16 min; log times 22:04–22:23 UTC).

**Branch naming:** `agents/claude-code/<task>` sub-branches cannot exist next to `agents/claude-code` in git (`cannot lock ref`), so Claude Code uses `agents/claude-code-<task>`.

---

# Toolchain – Claude Code cloud container (2026-11-23, T-ENV-01) – superseded by the section above

**One command:** `Tools/sandbox/bootstrap_cloud.sh --templates` (idempotent, no root package manager).

| Tool | Version | How | Verified |
|---|---|---|---|
| Blender | **5.2.4 LTS** (exact studio version) | official `bpy==5.2.4` wheel (PyPI, cp313) in `/opt/uwtools/venv` + `blender` CLI shim `/opt/uwtools/bin/blender` | `blender -b --version` → `Blender 5.2.4 LTS`; no X/GL stubs needed (the image ships libX11/libGL) |
| Godot | **4.7.2.stable.official.ed1daf0bf** | official binary from GitHub Releases, SHA512 checked | `godot --headless --version` |
| Export templates | 4.7.2.stable, Linux + Windows x86_64 only | `.tpz` from GitHub Releases, 5 files extracted to `~/.local/share/godot/export_templates/4.7.2.stable/` | `Tools/build/build_linux.sh` → exit 0 (71 MB + 95 MB PCK), `UW_BUILD_SABOTAGE=1` → exit 6 |
| git-lfs | 3.4.1 | preinstalled | `git lfs pull` OK (LFS host reachable here) |
| Xvfb, ffmpeg | system | preinstalled | – |
| **Vulkan on CPU** | Mesa **lavapipe** (`/opt/lavapipe/lvp_icd.json`, LLVM 20, 256-bit) | preinstalled | Godot prints `Vulkan 1.4.335 - Forward+ - Using Device #0: llvmpipe` |
| Machine | 4 vCPU, 15 GB RAM, no GPU | – | – |

Repo defaults work unchanged: the script links `/workspace/tools/godot` and `/workspace/tools/blender/blender`.

**Network here:** `github.com` + release assets, PyPI, LFS: yes. `download.blender.org` and its mirrors: **blocked** (hence the bpy wheel).

### What is new compared with every earlier box
1. **The shipping renderer Forward Plus runs** (Vulkan via lavapipe under Xvfb):
   `Tools/godot_phase8_capture.sh --renderer fwdplus --script res://Tests/tools/capture_m01_review.gd`
   (`--renderer auto` picks it whenever a lavapipe ICD exists). Same shader/GI/fog/tonemap path as a GPU,
   **CPU speed** – an image proves the look, never the frame rate.
2. **Deterministic video** with Godot's Movie Maker: `--write-movie out.avi --fixed-fps 30`. The exported
   **release binary** recorded 240 frames of M01 at 1920×1080 in Forward Plus in 53 s (15 % of real time),
   so a full 10–15 min mission video takes about 1–1.5 h of wall clock – feasible in the background.
3. Exact Blender 5.2.4 LTS (earlier sandboxes had 5.0.1 via the Python-3.11 wheel).

### Baseline on this container (2026-11-23, `main` = `e34ebc6`)
`./Tests/run_all.sh` → **RUN_ALL: PASS**, 749 checks (smoke 12, uwp 58, import 71, AI 102, boot 7, HUD 40,
level 23, mission 109, player 171, vehicle 88, weapon 68), 1 min 24 s wall clock.
One toolchain fix was needed: `Tools/underworld_pipeline/tests/run_tests.sh` looked for a numpy interpreter only
in fixed paths; it now also takes the shebang interpreter of a bpy-wheel `blender` shim (FAIL before: "no python
with numpy found"; the check itself is unchanged).

### Still not possible here
- GPU frame times / 1 % lows, driver bugs, real-time feel (camera, driving) – needs real hardware (T-BUILD-02 GPU part).
- Cycles on GPU: Cycles runs on the CPU (fine for review renders, slow for heavy bakes).

---

# (historic) Toolchain on a locked-down sandbox (2026-11-22, Arena agent session)

The docs assume the original studio box: `/workspace/tools/blender/blender` (Blender 5.2.4 LTS
binary) and `/workspace/tools/godot` (Godot 4.7.2 release binary), plus `git-lfs` and Mesa
llvmpipe for Phase 8 captures. **The M01 mission/level work in this session ran on a different,
much more restricted machine.** This file records exactly what that machine could do, so the
next agent does not waste a day rediscovering it, and so every result below can be reproduced.

## 1. What the sandbox allows

| Thing | Status | Consequence |
|---|---|---|
| Outbound HTTP | only `github.com`, `codeload.github.com`, `api.github.com`, `registry.npmjs.org`, `pypi.org`, `files.pythonhosted.org` | **GitHub Release assets are unreachable** (`release-assets.githubusercontent.com` is not allowed) → no official Godot binary, no Blender binary download |
| `git-lfs` | binary not installed, and LFS objects are served from `github-cloud.githubusercontent.com` (blocked) | **No asset binaries.** Every `.glb`/`.blend`/`.png` in `Assets/` and `Blender/Source/` is a 130-byte pointer file |
| `apt` / Debian mirrors | blocked | no system packages (`pkg-config`, X11 headers, Mesa, `git-lfs`, `xvfb`) |
| Display / GPU | none (no `/dev/dri`, no Mesa, no launcher) | **no rendering at all** – Phase 8 capture is impossible here |
| CPU / RAM | 2 vCPU, 3 GB RAM (+6 GB swap added) | long compiles, `scons -j2` |
| Python | 3.11 system + a venv at `/usr/local/venv` | |

## 2. What was installed instead (reproducible)

```bash
# 1. Blender, via the PyPI bpy wheel (Python 3.11 -> newest wheel is Blender 5.0.1, not 5.2.4)
python3 -m venv /usr/local/venv
/usr/local/venv/bin/pip install bpy==5.0.1 pillow scons "gdtoolkit==4.*"

# 2. The wheel links desktop X/GL libraries the image does not ship. They are stubbed with
#    no-op shared objects (headless Blender never opens a display):
#    /usr/local/tools/xstub/lib/libXrender.so.1, libXfixes.so.3, libXi.so.6,
#    libxkbcommon.so.0, libSM.so.6, libICE.so.6, libGL.so.1  ->  ../libXstub.so
#    LD_LIBRARY_PATH=/usr/local/tools/xstub/lib

# 3. A `blender` CLI shim that speaks Blender's headless flags but runs the bpy module:
#    /usr/local/tools/blender/blender -b --factory-startup --python-exit-code N --python F -- args
BLENDER=/usr/local/tools/blender/blender ./Tools/uwp validate <file.blend>

# 4. Godot 4.7.2 built from the source tarball (headless: no X11, no Wayland, no audio servers)
#    A stub pkg-config keeps Godot's optional-library probes honest (everything "not installed"),
#    thirdparty/ supplies freetype/pcre2/zstd/mbedtls/... so the build needs no system dev libs.
cd godot-4.7.2-stable
PATH=/usr/local/tools/bin:$PATH /usr/local/venv/bin/scons platform=linuxbsd target=editor \
  x11=no wayland=no alsa=no pulseaudio=no dbus=no speechd=no fontconfig=no udev=no touch=no \
  tests=no accesskit=no vulkan=no opengl3=no -j2
GODOT=/tmp/godot-4.7.2-stable/bin/godot.linuxbsd.editor.x86_64

# 5. GDScript syntax/lint without Godot: gdparse / gdlint (gdtoolkit)
gdparse GodotProject/Scripts/mission/mission_manager.gd
```

`Tools/uwp` and the test scripts already honour `BLENDER=` and `GODOT=`, so no repo change is
needed. `Tools/uwp review-sheet` runs in system `python3` and needs Pillow (`/usr/local/bin/python3`
was pointed at the venv).

## 3. What is proven here vs. what is not

| Proven on the sandbox | Not provable here |
|---|---|
| `Tools/underworld_pipeline` generator + validator + exporter on procedurally built assets (uwp tool suite) | any **rendered** image (Cycles), any in-engine screenshot |
| Godot 4.7.2 headless: project import, GDScript, scene/glTF parsing, physics, AI, vehicles, weapons, missions | Forward Plus / gl_compatibility look, FPS, camera feel, animation blending quality |
| `Tests/run_all.sh` structure and all logic-level tests | the **real** hero assets (`Assets/**/*.glb` are placeholders here) |

The gameplay suite's asset-dependent tests (player visual clip validation, vehicle assembly from
`VH_Sedan_01.glb`, weapon model sockets, `Scenes/Levels/LA_CallowayAve_Block.tscn`) cannot be
judged on this machine. They are reported separately and must be re-run on the studio box.

## 4. Carrying this session back to the studio box

```bash
cd /workspace/UNDERWORLD && git lfs pull
./Tests/run_all.sh                      # must print RUN_ALL: PASS with the REAL assets
BLENDER=/workspace/tools/blender/blender GODOT=/workspace/tools/godot ./Tests/run_all.sh
```

Nothing in this session depends on the sandbox paths: no repo file points at `/tmp` or
`/usr/local`. The only sandbox-specific artefact is `GodotProject/Tests/tools/build_asset_cache.gd`
(a dev helper that writes placeholder scenes when LFS binaries are missing; it refuses to run when
real assets are present and is not part of the merge gate).

---

# Session 2 (2026-11-22, Auftrag 02): a **fresh** sandbox, and how the real assets came back

The container for Auftrag 02 was new: **none** of the `/workspace/tools` or `/usr/local/tools`
artefacts from session 1 existed, `git lfs` was still absent, and every binary in the tree was a
130-byte LFS pointer again. Everything below was rebuilt from scratch in ~75 minutes and is
reproducible.

## 5. What had to be rebuilt

| Piece | How | Result |
|---|---|---|
| Python venv | `python3 -m venv /usr/local/venv` | 3.11.2 |
| Blender (bpy wheel) | `pip install bpy==5.0.1 pillow scons "gdtoolkit==4.*"` | `bpy` 5.0.1 |
| X/GL stubs | see §6 — the naive "one no-op per library" approach from §2 **does not work** | `import bpy` OK |
| `blender` shim | `/usr/local/tools/blender/blender` (python shim, sets its own `LD_*`) | `blender -b --version` |
| Godot 4.7.2 | `git clone --depth 1 --branch 4.7.2-stable`, then the scons line from §2 | **00:49:53** on 2 vCPU, 153 MB binary |
| pkg-config | stub at `/usr/local/tools/bin/pkg-config` (always "not installed") | Godot probes honest |

## 6. The X/GL stub problem (this is the part that eats a day)

`libusd_ms.so` inside the bpy wheel needs **155** X11/GL/Xkb symbols, and it needs them as *real
exports of a library* — not as stubs of the library name. A single no-op `libXstub.so` symlinked
to `libX11.so.6`, `libXfixes.so.3`, … fails, because the dynamic linker resolves each symbol
against the library the binary was linked against, and a stub that only defines `uw_stub_X11()`
exports nothing.

What works: **one** shared object that defines *every* unresolved symbol, loaded via `LD_PRELOAD`
so it satisfies the loader before any of the missing libraries are searched.

```bash
# 1. collect every unresolved X*/gl*/Xkb* symbol from every .so in the wheel
/usr/local/venv/bin/python - <<'PY'
import subprocess, re, glob
libs = glob.glob("/usr/local/venv/lib/python3.11/site-packages/bpy/lib/*.so") \
     + glob.glob("/usr/local/venv/lib/python3.11/site-packages/bpy/*.so")
want = set()
for lib in libs:
    out = subprocess.run(["nm", "-D", "-u", lib], capture_output=True, text=True).stdout
    for line in out.splitlines():
        p = line.split()
        if not p: continue
        s = p[-1].split("@")[0]            # strip "@V_0.5.0" version tags
        if re.match(r"^(_?(X|xkb|Xi|Xinerama|Xext|Xrender|Xfixes|Xcursor|Xrandr|Xxf86vm|SM|ICE|gl|GL)[A-Za-z_])", s):
            want.add(s)
src = ["/* headless stubs: nothing here is ever really called */"] + [f"void* {s}(void) {{ return 0; }}" for s in sorted(want)]
open("/tmp/stub_all.c", "w").write("\n".join(src) + "\n")
PY
gcc -shared -fPIC -o /usr/local/tools/xstub/lib/libuwheadless.so /tmp/stub_all.c
# 2. empty placeholders so the loader finds a file for the DT_NEEDED names
for n in X11 Xext Xrender Xfixes Xcursor Xi Xinerama Xrandr Xxf86vm xkbcommon SM ICE GL; do
  ln -sf libuwheadless.so /usr/local/tools/xstub/lib/lib$n.so.6
done
export LD_PRELOAD=/usr/local/tools/xstub/lib/libuwheadless.so
export LD_LIBRARY_PATH=/usr/local/tools/xstub/lib
/usr/local/venv/bin/python -c "import bpy; print(bpy.app.version_string)"   # -> 5.0.1
```

Three traps, all hit:
- `nm -D -u` prints versioned names (`xkb_context_new@V_0.5.0`) — they have to be stripped, or
  the C file will not compile.
- X11 needs both `libX11.so.6` **and** `libX11.so` present; `libxkbcommon.so.0` is what bpy
  actually links, not `.so.1`.
- `glXGetProcAddress` must not return a null pointer to a **no-op with the wrong signature** in
  code paths that call it, but for `import bpy` (no GL context) `return 0` is enough.

`/usr/local/tools/blender/blender` sets `LD_PRELOAD`/`LD_LIBRARY_PATH` itself and re-`exec`s, so
`BLENDER=/usr/local/tools/blender/blender ./Tests/run_all.sh` works with a clean environment. Its
shebang points at `/usr/local/venv/bin/python` because system `python3` has no `bpy`.

## 7. Git LFS is still unavailable — the real binaries came back out of *history*

`release-assets.githubusercontent.com`, `github-cloud.githubusercontent.com` and
`objects.githubusercontent.com` are all still blocked (`curl: (35) SSL_ERROR_SYSCALL` / no
route), there is no Go to build git-lfs, and npm/PyPI ship no binary. **Do not retry these.**

The binaries themselves are not lost, though: PR #14 committed them as **regular blobs**, and
PR #15 replaced them with LFS pointers afterwards. 106 of the 114 pointers in `HEAD` can be
restored **byte-identically** from that history:

```bash
git fetch --unshallow origin        # the arena clone is shallow (1 commit) by default
python3 Tools/sandbox/restore_lfs_from_history.py
```

The tool (in the repo, so it survives a sandbox reset) reads every
`version https://git-lfs.github.com/spec/v1` pointer in the working tree, walks all revisions of
that exact path and restores the first blob whose **SHA-256 matches the pointer's `oid`** and
whose size matches — a wrong or corrupt file can therefore never be restored. It then marks all
114 pointer paths `git update-index --skip-worktree`, so the binaries can never be committed back
as plain blobs: `git status` stays clean and `git add -A` ignores them.

> Undo with `git update-index --no-skip-worktree <path>` and `git checkout -- <path>`; that brings
> the LFS pointer back.

Still missing after the restore (8 files, never in history as blobs): the three
`Docs/ArtDirection/Concepts/CA_Jason_*.jpg`, the five `Docs/Reviews/sheets/*_ref_compare.png`
and the six `Docs/Reports/renders_m01/*.png` from PR #14's report.
None of them is needed by `Tests/run_all.sh`; the silhouette check reports them as
`WARN CONCEPT_UNAVAILABLE`, exactly as in session 1.

## 8. Verified baseline on this sandbox (2026-11-22)

`./Tests/run_all.sh` with `BLENDER=/usr/local/tools/blender/blender` and
`GODOT=/tmp/godot-src/bin/godot.linuxbsd.editor.x86_64`:

```
smoke 12 · uwp 58 · asset import 71 · AI 80 · mission 75 · player 137 · vehicle 88 · weapon 68
= 589 checks, RUN_ALL: PASS
```

Identical to the numbers in the work order §3, **with the real assets**, not placeholders. The
four sabotage modes give the documented failures:

| Mode | FAIL count |
|---|---|
| `UW_JASON_SABOTAGE=1` | 3 |
| `UW_VEHICLE_SABOTAGE=1` / `=2` | 9 / 22 |
| `UW_MISSION_SABOTAGE=1` | 5 |

`Tools/uwp validate-all` and `export-all` pass on all 17 `Blender/Source` assets (Blender 5.0.1
reads them; the LFS pointers obviously do not).

## 9. What is *still* not possible here

No GPU, no display, no Mesa → **no Phase-8 capture** (`Tools/godot_phase8_capture.sh` needs Xvfb +
llvmpipe), no Forward-Plus look, no FPS, no gameplay feel. Those stay "unverified" in the report.
Everything else in the work order — headless logic, AI, vehicles, weapons, missions, the asset
pipeline, `gdparse` — runs here.

## 10. C13 isolated gate and negative controls (T-QA-06)

Use absolute tool paths (`GODOT`, `BLENDER`, `UWP_PYTHON`). Prepare the texture cache once
with `python3 Tools/underworld_pipeline/fetch_sources.py --groups textures` if needed.
Set `UWP_CACHE` to share an existing absolute cache path across worktrees. By default
the wrapper uses the invoking checkout's `.cache/uwp_sources`.

```bash
Tools/sandbox/gate_fresh.sh "$(git rev-parse HEAD)"
# In an imported checkout, list every applicable mode, including older ones.
python3 Tools/sandbox/sabotage_table.py test_minimap UW_MINIMAP_SABOTAGE rotation footprints
python3 Tools/sandbox/test_qa.py
```

- **Gate.** Use a trusted commit. The wrapper creates a detached worktree under
  `$TMPDIR` (default `/tmp`), pulls LFS, checks for leftover pointers, imports the
  project and runs the unchanged `Tests/run_all.sh`. On early failure it runs just
  the missing gameplay suites for diagnosis. The wrapper still exits nonzero.
  `UW_TOOLCHAIN_SABOTAGE=1` exercises the existing preflight failure path.
  Keep the printed directory for the commit ID, import and gate logs, per-suite
  logs in `logs/`, and gameplay-only totals in `summary.log`. Clean worktrees are
  removed automatically. Inspect any dirty worktree before removing it.
- **Table.** The script prints Markdown to stdout and the log directory to stderr.
  Each run has a fresh save directory. A clean run must pass. Each debug mode
  must exit 1 with failed GPTEST checks and a FAIL result. Crashes, timeouts,
  engine errors and undetected controls make the script exit nonzero.
- **Tool tests.** The last command uses command doubles. It needs no game import.

## 11. Cloud setup and review drafts (15 December 2026)

Debian 13, CPU quota 2, RAM 8 GiB. Git LFS 3.6.1 works for both branches in this session. Godot 4.7.2.stable.official.ed1daf0bf was preinstalled. The system Blender was 4.3.2 and the default Python was 3.12. Instead we used the reviewed bootstrap with a seeded Python 3.13 venv (the Debian interpreter lacked ensurepip), the bpy 5.2.4 LTS shim, Pillow, numpy, scipy, soundfile and Linux/Windows x86_64 templates. Point GODOT, BLENDER and UWP_PYTHON at these local binaries. Keep the bootstrap HOME for template discovery. Only template installation was checked here.

Share the source cache across worktrees via UWP_CACHE. Populate it with `python3 Tools/underworld_pipeline/fetch_sources.py --groups textures --cache "$UWP_CACHE"` for existing pipeline checks only. The Poly Haven fetcher skips a directory containing any image and does not check hashes in this path. Do not ship the cache. Use complete worktrees for tests. The fresh gate now removes any inherited sparse patterns inside its own new worktree before pulling LFS.

Run `python3 Tools/sandbox/test_qa.py` for the standalone runner checks. Generate a journal and handoff draft with `python3 Tools/sandbox/handoff.py T-QA-06 "Summary" "Measured results" "Remaining work"`. After fetching and manually checking the gate, integration, handoffs and baseline, append `--reviewed <tested-sha>` to also print the proposed lane marker. The tool checks the local branch, commit and team ancestry. It cannot certify evidence or check remote freshness. Review and combine outstanding tasks before publishing the marker. It never writes files.

### Renderer-labelled comparisons

Run from an imported checkout with a rendering display. For the two revisions use the same script, fixed timestep, empty save folders and separate output directories.

```bash
UW_CAPTURE_DIR="$(mktemp -d)" UW_SAVE_DIR="$(mktemp -d)" "$GODOT" \
  --path GodotProject --rendering-method forward_plus --rendering-driver vulkan \
  --resolution 640x360 --fixed-fps 60 --audio-driver Dummy \
  --script "$PWD/Tools/sandbox/capture_quality.gd"
```

For software Vulkan prefix the command with `xvfb-run -a env VK_ICD_FILENAMES="$UW_LAVAPIPE_ICD"`. Mesa lavapipe identifies the adapter as llvmpipe. Check the log for four CAPTURE records and inspect every frame. This tool uses one static cell in each city, High, midday LA and overcast NY. Jason is shown in bind pose and the taxi is staged. No live traffic, weather, animation, distant cells or performance claims. Use the existing full-world scripts for those checks.

## Wine 9 for the Windows build (T-BUILD-05)

Works only with a clean environment, a virtual screen and with `dinput8` switched off:
```bash
Xvfb :77 -screen 0 1920x1080x24 &
env -i HOME=$HOME USER=$USER DISPLAY=:77 PATH=/usr/bin:/bin LANG=C.UTF-8 VK_ICD_FILENAMES=<lavapipe>/lvp_icd.json \
  WINEPREFIX=<empty dir> WINEDEBUG=-all WINEDLLOVERRIDES=mscoree,mshtml,dinput8= wine Underworld.exe < /dev/null
```
Start it in the background: Wine keeps the calling shell open. Never quote frame rates from it.
