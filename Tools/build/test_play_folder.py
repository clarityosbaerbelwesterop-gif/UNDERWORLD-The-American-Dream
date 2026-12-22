"""The playable branch: parts join back to the exact game and a broken download is refused (T-BUILD-05)."""
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import make_play_folder as mpf

GAME = b"#!/usr/bin/env bash\necho \"GAME $(stat -c %s Underworld.pck) $*\"\n"


class PlayFolderTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.pck = bytes(i * 7 % 251 for i in range(2500))
        for name, player in (("windows", "Underworld.exe"), ("linux", "Underworld.x86_64")):
            (self.root / name).mkdir()
            (self.root / name / "Underworld.pck").write_bytes(self.pck)
            (self.root / name / player).write_bytes(GAME if name == "linux" else b"MZ" * 800)
        self.out = self.root / "play"

    def build(self):
        mpf.build(self.root / "windows", self.root / "linux", self.out, "Test", part_bytes=1000)
        if os.environ.get("UW_PLAYFOLDER_SABOTAGE") == "1":   # negative control: a truncated download
            part = self.out / "teile/Underworld.pck.02"
            part.write_bytes(part.read_bytes()[:-1])

    def start(self, *args):
        return subprocess.run(["bash", self.out / "spiel_starten.sh", *args], text=True, capture_output=True, timeout=20)

    def test_first_start_joins_the_exact_game_and_runs_it(self):
        self.build()
        self.assertFalse((self.out / "Underworld.pck").exists(), "the big file must be stored in parts")
        result = self.start("--windowed")
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("GAME 2500 --windowed", result.stdout)
        self.assertEqual((self.out / "Underworld.pck").read_bytes(), self.pck)

    def test_second_start_does_not_join_again(self):
        self.build()
        self.start()
        self.assertNotIn("zusammengesetzt", self.start().stdout)

    def test_new_version_replaces_the_joined_file(self):
        self.build()
        self.start()
        self.pck += b"more"
        for name in ("windows", "linux"):
            (self.root / name / "Underworld.pck").write_bytes(self.pck)
        mpf.build(self.root / "windows", self.root / "linux", self.out, "Test 2", part_bytes=1000)
        self.assertIn("GAME 2504", self.start().stdout)

    def test_missing_part_is_refused_and_leaves_no_broken_file(self):
        self.build()
        (self.out / "teile/Underworld.pck.03").unlink()
        result = self.start()
        self.assertEqual(result.returncode, 1)
        self.assertIn("unvollstaendig", result.stderr)
        self.assertFalse((self.out / "Underworld.pck").exists())

    def test_different_exports_are_refused(self):
        (self.root / "linux/Underworld.pck").write_bytes(b"other")
        with self.assertRaises(SystemExit):
            self.build()

    def test_windows_script_lists_every_part_with_windows_line_endings(self):
        self.build()
        bat = (self.out / "SPIEL_STARTEN.bat").read_bytes()
        self.assertEqual(bat.count(b"\n"), bat.count(b"\r\n"))
        self.assertIn(b'call :join "Underworld.pck" "2500" '
                      b'"teile\\Underworld.pck.01+teile\\Underworld.pck.02+teile\\Underworld.pck.03"', bat)
        self.assertIn(b'call :join "Underworld.exe" "1600"', bat)
        bat.decode("ascii")   # umlauts would be garbage in the Windows console

    def test_no_file_is_too_big_and_no_placeholder_is_left(self):
        self.build()
        for path in self.out.rglob("*"):
            if path.is_file():
                self.assertLessEqual(path.stat().st_size, mpf.PART_BYTES)
                if path.suffix in (".md", ".txt", ".sh", ".bat") and path.name != "LIZENZEN.md":
                    self.assertNotRegex(path.read_text(encoding="utf-8"), r"@[A-Z_]+@")


if __name__ == "__main__":
    unittest.main()
