# Repos and skill sources for Claude Code (vetted)

Written 2026-12-13. Long-form reviews and security notes: `Docs/SKILLS_AND_TOOLS.md` (binding security rules there). **None of these repos are vendored into this repository**; clone read-only outside the repo, pin the commit below, read markdown in place. Project docs (TDs, QUALITY_GATE, asset_budgets, naming/axes, `uwp`) always win over a skill.
Our own distilled skills for this game are in `.claude/skills/uw-*` – start there; use the external ones only to deepen a topic.

## The project
| Repo | Use |
|---|---|
| `https://github.com/clarityosbaerbelwesterop-gif/UNDERWORLD-The-American-Dream` (private, owner account) | the game; your branch `agents/claude-code`, integration `agents/team-1`, release line `main` (not yours) |

## External skill repos (verdicts from Bot 1 review, 2026-11-22/28)
| Repo | Pinned commit | Licence | Verdict | Read for |
|---|---|---|---|---|
| setcodes/gamedev-skills | `096c224` | MIT | USE | `godot-gamedev`, `game-designer`, `blender-game-assets` (headless helpers only; its MCP bridge is not allowed) |
| majidmanzarpour/blender-game-skills | `f0ef293` | MIT | USE | `blender-image-to-3d`: reference-compare modelling loop, `review_render.py --engine cycles` |
| sekaikx/ForgeSkills | `cefbba0` | Apache-2.0 | USE | orchestration/verification, blender-headless, modular kit, texture, animation, lighting (Godot skills never executed by authors: verify flags on 4.7.2) |
| gamedev-skills/awesome-gamedev-agent-skills | `c6ca6c4` | Apache-2.0 | USE (Godot + workflow folders only) | `godot-gdscript-headless-testing`, `godot-gdscript`, `godot-3d-essentials`, `godot-physics`, `godot-nodes-scenes`, animation, resources, export |
| pbzona/godot-skills | `0ad8f3c` | MIT | USE (docs only) | 3D gameplay, navigation/AI, architecture, patterns |
| TheMarco/godot-game-skills | `06c2366` | MIT | USE (selective) | game-verification, performance-workflows, 3d-prop-integration, environment-wear (do not run `scripts/install.py`) |
| arjun988/blender-skills | `904f095d8f36a6e72adaebb08d07f884a074743d` | MIT | USE (markdown only; not the MCP path) | 94 Blender skills: `qa-review`, `godot-export`, `collision-proxy`, `lod-pipeline`, `sculpting`, `retopology`, `hair-groom`, `lookdev` … (naming/budget advice may conflict: project docs win) |
| proyecto26/blender-ai-plugin | `2075bda` | MIT | PARTLY | scripts for LOD, collision proxy, rig check, UV, bake – only via `blender -b --python`, never `import` (they run `main()` on import) |
| yi00it/blender-asset-mcp | `0fb15af` | MIT | PARTLY (read only) | algorithms in `handlers/assets.py`; **never** install the add-on/server |
| Sods2/godot-mcp | `204d1cd` | MIT | PARTLY, not installed | prefer `Tools/godot_phase8_capture.sh` and own capture scripts |
| nexu-io/opengame | `f17151f3cc7838ddbe13d9b94392e0f983fc341b` | Apache-2.0 | PARTLY | handbooks only (quality bar, game feel, 3C, weapons, enemies, verification, lighting); Studio/MCP/`install.sh` not allowed (telemetry on by default) |
| opengamehq/opengame | `70cdbf4f4f6181a6106d56b8bd421b15e2f73a13` | Apache-2.0 | PARTLY | 25 craft skills (markdown, no CLI/helpers): `opengame-quality-bar` (19 cheap tells, fresh-context reviewer), `review-rubric`, `opengame-scene-audit` |
| runpod/runpod-plugins-official | `0758cda39a2e5e9bdb5a6fe438433bcfc8c15e37` (2.6.1) | Apache-2.0 | USE by owner order 2026-12-24 (TD-046) | Runpod skills (`runpod`, `runpod-mcp`, `runpod-pod-deploy`, `runpod-usage`) and the hosted MCP server `https://mcp.runpod.io/`; no hooks in the plugin; nothing that costs money without the owner's yes; `runpodctl`/Flash not installed |
| AndreaDev3D/marmor | `d79e7573758b69aa1186d905255d49cf9c21836b` (0.6.0) | GPL-3.0-or-later | USE as an external tool by owner order 2026-12-24 (TD-047) | Headless modelling engine with a pipe language, writes glTF; only `marmor-cli` is built, from source, outside the repository; never vendored, never shipped; server, MCP server, npm package and prebuilt wasm are not used |
| Donchitos/Claude-Code-Game-Studios | `abc0de7` (v1.3.0) | MIT | PARTLY | optional agents (godot-specialist, godot-gdscript-specialist, godot-shader-specialist, technical-artist, level-designer, qa-lead, performance-analyst, release-manager) into `~/.claude/agents/` **after review**; no hooks, no template overlay |
| maystudios/claude-skills (`25145cf`), kevinpbuckley/unreal-engine-skills (`bbddc3c`, no licence), leigest519/OpenGame (`c9bea377…`), Mosberg/*, Swih/*, HunLuanZhiZhu/* | – | – | **SKIP** | wrong engine, no licence, paid APIs/runtime pip, or untested MCP bundles |
| ahujasid/blender-mcp (`7f31a46…`) | – | MIT | **NOT installed/run** | needs live GUI Blender, runs arbitrary Python (`exec`) |

Typical phase → skill mapping (full table: `Docs/QUALITY_GATE.md` §10, master prompt §15): reference board → `blender-director`/`reference-image-match` + `opengame-quality-bar`; modelling → `hard-surface`/`vehicle-artist`/`prop-artist`/`environment-artist`/`character-artist`/`sculpting`/`retopology`; materials → `uv-workflow`/`texture-workflow`/`materials`/`lookdev`; renders → `lighting`/`rendering`; independent review → `qa-review` + `review-rubric`; Godot → `godot-gdscript-headless-testing`, `godot-3d-essentials`, `godot-physics`, `game-verification`, `performance-workflows`.
Style packs allowed: realistic-style, dark-gritty-mood, genre-shooter, genre-action-combat, genre-open-world-sandbox, genre-racing-sports. All other styles/horror/anime packs are off-limits for UNDERWORLD.

## Data/asset sources actually used (all CC0/CC-BY, see `Docs/ASSET_LICENSES.md`)
MakeHuman / MPFB2 hm08 base + system assets + faceunits/visemes + `walk1.bvh` (CC0) · Poly Haven PBR materials and terrain textures (CC0) · CMU Graphics Lab mocap (check licence text before use, log it) · everything else (audio, decals, FX textures, skin/clothing detail) is generated by our own code.
New sources: CC0 or CC-BY only, logged **immediately** (source, URL, licence, date, what was derived). Tools: Blender, Godot, ArmorPaint/Krita-class free tools; nothing paid (E-4).

## Tooling bootstrap on your machine
`Tools/sandbox/bootstrap_cloud.sh --templates` (idempotent, no root package manager; fetches Blender 5.2.4 as `bpy==5.2.4` wheel + CLI shim, Godot 4.7.2 with SHA512 check, Linux/Windows templates) – **read it before running** (we never run unreviewed installers). Alternative: install the official binaries manually, then `pip install pillow` into Blender's bundled Python and create a venv with `numpy scipy soundfile`. Record your actual versions in `Docs/TOOLCHAIN_SANDBOX.md`.
