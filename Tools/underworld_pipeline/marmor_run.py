"""uwp build-marmor: run the pinned Marmor CLI on a .marmor script (T-PIPE-08). Plain Python, no Blender.

  UW_MARMOR=/path/to/marmor Tools/uwp build-marmor <script.marmor> --out <raw.glb> [--render p.png] [--require Wheel_FL,Door_FL]

Marmor (https://github.com/AndreaDev3D/marmor, GPL-3.0-or-later) is an external tool. Neither its code nor its
binary belongs into this repository: UW_MARMOR points at a binary built from the pinned commit. The merge gate
never needs it, because generated .blend/.glb files are committed. The result is a RAW mesh: sockets, collision,
TD-005 names and the .blend source are a later Blender step that does not exist yet.
Exit codes follow Tools/uwp: 0 PASS, 1 validation, 2 export, 4 usage (tool missing or not the pinned version).
"""
import argparse
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
PIN_COMMIT = "d79e7573758b69aa1186d905255d49cf9c21836b"
PIN_VERSION = "marmor 0.6.0"
OK, VALIDATION, EXPORT, USAGE = 0, 1, 2, 4


class MarmorError(Exception):
    def __init__(self, code, text):
        super().__init__(text)
        self.code = code


def clean_env():
    """Only what a local command needs: no tokens, no proxy, no Blender for Marmor's .blend bridge."""
    return {k: os.environ[k] for k in ("PATH", "HOME", "TMPDIR", "LANG") if k in os.environ}


def find_marmor():
    path = os.environ.get("UW_MARMOR", "")
    how = f"build it outside the repository from commit {PIN_COMMIT[:12]} (Docs/Handoffs/claude-code/T-PIPE-08.md)"
    if not path:
        raise MarmorError(USAGE, f"UW_MARMOR is not set: {how}")
    exe = Path(path).resolve()
    if not exe.is_file() or not os.access(exe, os.X_OK):
        raise MarmorError(USAGE, f"UW_MARMOR={path} is not an executable file: {how}")
    if exe.is_relative_to(REPO):
        raise MarmorError(USAGE, f"UW_MARMOR={path} lies inside the game repository; the GPL tool stays outside")
    try:
        got = subprocess.run([str(exe), "version"], env=clean_env(), capture_output=True, text=True, timeout=30).stdout.strip()
    except (OSError, UnicodeDecodeError, subprocess.TimeoutExpired) as e:
        raise MarmorError(USAGE, f"UW_MARMOR={path} does not run: {e}") from None
    if got != PIN_VERSION:
        raise MarmorError(USAGE, f"UW_MARMOR reports '{got}', pinned is '{PIN_VERSION}'")
    return exe


def read_glb(path):
    """Node names with their triangle counts (0 for empties) from the JSON chunk."""
    data = Path(path).read_bytes()
    if len(data) < 20 or data[:4] != b"glTF" or struct.unpack("<I", data[8:12])[0] != len(data):
        raise MarmorError(EXPORT, f"{path} is not a complete .glb")
    size = struct.unpack("<I", data[12:16])[0]
    try:
        doc = json.loads(data[20:20 + size])
    except ValueError:
        raise MarmorError(EXPORT, f"{path} has a broken JSON chunk") from None
    acc = doc.get("accessors", [])

    def tris(prim):
        return acc[prim["indices"] if "indices" in prim else prim["attributes"]["POSITION"]]["count"] // 3
    nodes = {}
    for n in doc.get("nodes", []):  # glTF allows equal names: add up, never overwrite
        count = sum(tris(p) for p in doc["meshes"][n["mesh"]]["primitives"]) if "mesh" in n else 0
        nodes[n.get("name", "")] = nodes.get(n.get("name", ""), 0) + count
    return nodes


def run(script, out, render=None, require=(), timeout=900):
    script, out = Path(script).resolve(), Path(out).resolve()
    if not script.is_file():
        raise MarmorError(USAGE, f"no such script: {script}")
    if out.suffix != ".glb":
        raise MarmorError(USAGE, "--out must be a .glb (our own Blender step writes the .blend)")
    exe = find_marmor()
    out.parent.mkdir(parents=True, exist_ok=True)
    # Build beside the target and move into place, so a failed run never leaves a stale or half file as the result.
    with tempfile.TemporaryDirectory(dir=out.parent) as tmp:
        raw, png = Path(tmp) / "raw.glb", Path(tmp) / "render.png"
        cmd = [str(exe), "eval", "--strict", "--no-fs", "--critique", "--scene", "--out", str(raw)]
        if render:
            cmd += ["--render", str(png), "--view", "iso", "--size", "1024"]
        try:
            res = subprocess.run(cmd + [str(script)], env=clean_env(), cwd=tmp, capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired:
            raise MarmorError(EXPORT, f"marmor ran longer than {timeout} s") from None
        sys.stdout.write(res.stdout)
        if res.returncode or not raw.is_file():
            raise MarmorError(EXPORT, f"marmor exit {res.returncode}: {res.stderr.strip()[-2000:]}")
        if render and not png.is_file():
            raise MarmorError(EXPORT, "marmor wrote no render")
        nodes = read_glb(raw)
        missing = [n for n in require if n not in nodes]
        if missing:
            raise MarmorError(VALIDATION, "nodes missing in the Marmor result: " + ", ".join(missing))
        if not any(nodes.values()):
            raise MarmorError(VALIDATION, "the Marmor result has no triangles")
        if render:  # only together with the mesh it shows; may lie on another disk
            Path(render).resolve().parent.mkdir(parents=True, exist_ok=True)
            shutil.move(png, Path(render).resolve())
        os.replace(raw, out)
    return nodes


def main(argv=None):
    p = argparse.ArgumentParser(prog="uwp build-marmor", description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("script")
    p.add_argument("--out", required=True)
    p.add_argument("--render", help="Marmor's own studio render (PNG)")
    p.add_argument("--require", default="", help="comma list of node names that must exist")
    a = p.parse_args(argv)
    try:
        nodes = run(a.script, a.out, a.render, [n for n in a.require.split(",") if n])
    except MarmorError as e:
        print(f"[UWP] build-marmor: {e}", file=sys.stderr)
        return e.code
    print(f"[UWP] build-marmor: {a.out} nodes={len(nodes)} tris={sum(nodes.values())} (raw mesh, not a game asset yet)")
    return OK


if __name__ == "__main__":
    sys.exit(main())
