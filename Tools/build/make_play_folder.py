#!/usr/bin/env python3
"""UNDERWORLD - turn finished exports into a folder that can live in a Git branch (T-BUILD-05).

The owner asked for the playable game, unpacked, in a branch with one start command. GitHub refuses
files above 100 MB, and Git LFS has no room left for builds, so big files are stored in parts and
joined by the start scripts on first launch.

    make_play_folder.py --windows Builds/windows --linux Builds/linux --out <folder> --stand "21.12.2026"

Both exports must come from the same commit: they share one Underworld.pck.
"""
from __future__ import annotations

import argparse
import filecmp
import hashlib
import shutil
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
TEMPLATES = Path(__file__).resolve().parent / "play"
PART_BYTES = 95_000_000
BRANCH = "agents/claude-code-spiel"
GIT_URL = "https://github.com/clarityosbaerbelwesterop-gif/UNDERWORLD-The-American-Dream"


def split(src: Path, parts_dir: Path, part_bytes: int) -> list[str]:
    """Copy src into numbered parts; returns their names in order."""
    names = []
    with src.open("rb") as f:
        while chunk := f.read(part_bytes):
            name = f"{src.name}.{len(names) + 1:02d}"
            (parts_dir / name).write_bytes(chunk)
            names.append(name)
    return names


def sha256(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        while chunk := f.read(1 << 20):
            h.update(chunk)
    return h.hexdigest()


def build(windows: Path, linux: Path, out: Path, stand: str, part_bytes: int = PART_BYTES) -> None:
    exe, pck = windows / "Underworld.exe", windows / "Underworld.pck"
    elf, linux_pck = linux / "Underworld.x86_64", linux / "Underworld.pck"
    for p in (exe, pck, elf, linux_pck):
        if not p.is_file() or p.stat().st_size == 0:
            raise SystemExit(f"make_play_folder: missing or empty export: {p}")
    if not filecmp.cmp(pck, linux_pck, shallow=False):
        raise SystemExit("make_play_folder: the Windows and Linux exports differ, export both from one commit")
    parts = out / "teile"
    parts.mkdir(parents=True, exist_ok=True)
    for old in parts.iterdir():
        old.unlink()
    sizes = {p.name: p.stat().st_size for p in (exe, pck, elf)}
    names = {}
    for src in (exe, pck, elf):
        if sizes[src.name] > part_bytes:
            names[src.name] = split(src, parts, part_bytes)
            (out / src.name).unlink(missing_ok=True)
        else:
            shutil.copyfile(src, out / src.name)
    linux_joins = "\n".join(f"join {n} {sizes[n]}" for n in ("Underworld.pck", "Underworld.x86_64") if n in names)
    windows_joins = "\n".join(
        f'call :join "{n}" "{sizes[n]}" "' + "+".join(f"teile\\{p}" for p in names[n]) + '"\nif errorlevel 1 goto broken'
        for n in ("Underworld.exe", "Underworld.pck") if n in names)
    zip_dir = f"{GIT_URL.rsplit('/', 1)[1]}-{BRANCH.replace('/', '-')}"
    values = {"@LINUX_JOINS@": linux_joins, "@WINDOWS_JOINS@": windows_joins, "@STAND@": stand,
              "@BRANCH@": BRANCH, "@GIT_URL@": GIT_URL + ".git", "@ZIP_DIR@": zip_dir,
              "@ZIP_URL@": f"{GIT_URL}/archive/refs/heads/{BRANCH}.zip"}
    for template in sorted(TEMPLATES.glob("*.in")):
        text = template.read_text(encoding="utf-8")
        for key, value in values.items():
            text = text.replace(key, value)
        target = out / template.name[: -len(".in")]
        crlf = target.suffix in (".bat", ".txt")
        target.write_bytes((text.replace("\n", "\r\n") if crlf else text).encode("utf-8"))
        if target.suffix == ".sh":
            target.chmod(0o755)
    (out / "Underworld.x86_64").exists() and (out / "Underworld.x86_64").chmod(0o755)
    shutil.copyfile(REPO / "Docs/ASSET_LICENSES.md", out / "LIZENZEN.md")
    (out / ".gitattributes").write_text("* -text\n", encoding="utf-8")   # never change line endings or bytes
    (out / ".gitignore").write_text("".join(f"/{n}\n" for n in sorted(names)) + "*.tmp\n", encoding="utf-8")
    (parts / "pruefsummen.sha256").write_text(
        "".join(f"{sha256(p)}  {p.name}\n" for p in (exe, pck, elf)), encoding="utf-8")
    print(f"make_play_folder: {out} ready, {sum(len(v) for v in names.values())} parts, "
          f"{sum(f.stat().st_size for f in out.rglob('*') if f.is_file() and '.git/' not in str(f)) / 1e6:.0f} MB")


def main(argv: list[str] | None = None) -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--windows", type=Path, required=True)
    ap.add_argument("--linux", type=Path, required=True)
    ap.add_argument("--out", type=Path, required=True)
    ap.add_argument("--stand", required=True, help="what the readme calls this version, e.g. 21.12.2026")
    args = ap.parse_args(argv)
    build(args.windows, args.linux, args.out, args.stand)
    return 0


if __name__ == "__main__":
    sys.exit(main())
