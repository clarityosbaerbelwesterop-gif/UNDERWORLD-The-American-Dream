"""Windows release guard tests. No real templates or game data required."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest

ENGINE = r"""#!/usr/bin/env bash
if [[ $2 == --version ]]; then echo '4.7.2.stable.official.test'; exit 0; fi
printf '%b\n' "$DIAGNOSTIC" >&2
exe="${!#}"
[[ $MODE == none ]] && exit "$RC"
printf 'MZ player' >"$exe"
[[ $MODE == linux ]] && printf '\x7fELF' >"$exe"
[[ $MODE == no_pck ]] || printf 'data' >"${exe%.exe}.pck"
exit "$RC"
"""


class BuildWindowsTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        self.template = self.root / ".local/share/godot/export_templates/4.7.2.stable/windows_release_x86_64.exe"
        self.template.parent.mkdir(parents=True)
        self.template.touch()
        self.script = self.root / "Tools/build/build_windows.sh"
        self.script.parent.mkdir(parents=True)
        shutil.copyfile(Path(__file__).with_name(self.script.name), self.script)
        for name, text in (("engine", ENGINE), ("wine", '#!/usr/bin/env bash\necho "$BANNER"\n')):
            (self.root / name).write_text(text)
            (self.root / name).chmod(0o700)

    def build(self, expected, *args, mode="complete", diagnostic="", rc=0, sabotage="", banner=""):
        env = dict(os.environ, HOME=str(self.root), GODOT=str(self.root / "engine"), WINE=str(self.root / "wine"),
                   MODE=mode, DIAGNOSTIC=diagnostic, RC=str(rc), UW_BUILD_SABOTAGE=sabotage, BANNER=banner)
        r = subprocess.run(["bash", self.script, *args], env=env, text=True, capture_output=True, timeout=20)
        self.assertEqual(r.returncode, expected, r.stdout + r.stderr)
        self.assertEqual("build_windows: OK" in r.stdout, expected == 0)
        return r.stdout

    def test_clean_build_says_nobody_started_it(self):
        self.assertIn("not started by anyone", self.build(0, diagnostic="WARNING: test"))

    def test_wine(self):
        self.assertIn("boots under Wine", self.build(0, "--wine", banner="UNDERWORLD: GameBoot"))
        self.build(8, "--wine", banner="something else")

    def test_export_errors(self):
        for kind in ("ERROR", "SCRIPT ERROR", "USER ERROR"):
            with self.subTest(kind=kind):
                self.build(6, diagnostic=rf"\033[31m{kind}: bad resource\033[0m")
        self.build(6, sabotage="1")
        self.build(23, rc=23)

    def test_files(self):
        self.build(0)
        for mode, status in (("none", 5), ("no_pck", 5), ("linux", 7)):
            with self.subTest(mode=mode):
                self.build(status, mode=mode)

    def test_missing_template(self):
        self.template.unlink()
        self.build(3)


if __name__ == "__main__":
    unittest.main()
