"""Runner tests for uwp build-marmor. A stub plays the binary: this proves OUR step, not Marmor itself.

UW_MARMOR_SABOTAGE=pin|nodes|stale removes one guard; the suite must then fail.
"""
import os
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[2]))
from underworld_pipeline import marmor_run as M

GLB = M.REPO / "Assets/Vehicles/VH_Pickup_01/VH_Pickup_01.glb"
STUB = """#!/bin/sh
if [ "$1" = version ]; then echo "{version}"; exit 0; fi
env > "{log}"; echo "$@" >> "{log}"
while [ $# -gt 0 ]; do [ "$1" = --out ] && out="$2"; shift; done
{body}
"""
MODE = os.environ.get("UW_MARMOR_SABOTAGE", "")


class Runner(unittest.TestCase):
    def setUp(self):
        self.dir = Path(tempfile.mkdtemp())
        self.addCleanup(shutil.rmtree, self.dir)
        saved = dict(os.environ)
        self.addCleanup(lambda: (os.environ.clear(), os.environ.update(saved)))
        self.script, self.out, self.log = self.dir / "a.marmor", self.dir / "o/a.glb", self.dir / "log"
        self.script.write_text("a = box(1, 1, 1)\n")
        if MODE == "pin":
            self.patch("find_marmor", lambda: Path(os.environ["UW_MARMOR"]))
        if MODE == "nodes":
            original = M.run
            self.patch("run", lambda s, o, r=None, require=(), timeout=900: original(s, o, r, (), timeout))
        if MODE == "stale":
            self.patch("read_glb", lambda path: {"Body": 1})

    def patch(self, name, value):
        old = getattr(M, name)
        setattr(M, name, value)
        self.addCleanup(setattr, M, name, old)

    def stub(self, version="marmor 0.6.0", body=f'cp "{GLB}" "$out"'):
        exe = self.dir / "marmor"
        exe.write_text(STUB.format(version=version, body=body, log=self.log))
        exe.chmod(0o755)
        os.environ["UW_MARMOR"] = str(exe)

    def fails(self, code, text, require=()):
        with self.assertRaises(M.MarmorError) as c:
            M.run(self.script, self.out, None, require)
        self.assertEqual(c.exception.code, code)
        self.assertIn(text, str(c.exception))

    def test_missing_tool_is_a_clear_usage_error(self):
        os.environ.pop("UW_MARMOR", None)
        self.fails(M.USAGE, "UW_MARMOR is not set")
        os.environ["UW_MARMOR"] = "/nonexistent/marmor"
        self.fails(M.USAGE, "not an executable")

    def test_tool_inside_the_repository_is_refused(self):
        os.environ["UW_MARMOR"] = str(M.REPO / "Tools/uwp")
        self.fails(M.USAGE, "inside the game repository")

    def test_other_version_is_refused(self):
        self.stub(version="marmor 0.7.0")
        self.fails(M.USAGE, "pinned is")

    def test_good_run_is_isolated_and_counted(self):
        self.stub()
        os.environ.update(FAKE_TOKEN="x", BLENDER_BIN="/bin/true")
        nodes = M.run(self.script, self.out, None, ["Wheel_FL"])
        self.assertTrue(self.out.is_file())
        self.assertGreater(sum(nodes.values()), 11870)
        log = self.log.read_text()
        self.assertNotIn("FAKE_TOKEN", log)
        self.assertNotIn("BLENDER_BIN", log)
        self.assertIn("--strict --no-fs", log)

    def test_missing_node_keeps_the_old_file(self):
        self.stub()
        self.out.parent.mkdir()
        self.out.write_bytes(b"old")
        self.fails(M.VALIDATION, "Wheel_XX", ["Wheel_XX"])
        self.assertEqual(self.out.read_bytes(), b"old")

    def test_failed_or_truncated_result_is_refused(self):
        self.stub(body="echo boom >&2; exit 3")
        self.fails(M.EXPORT, "boom")
        self.stub(body=f'head -c 5000 "{GLB}" > "$out"')
        self.fails(M.EXPORT, "not a complete")
        self.assertFalse(self.out.exists())


if __name__ == "__main__":
    unittest.main()
