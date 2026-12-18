"""Linux release guard regression tests. No real templates or game data required."""
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest


class BuildLinuxTest(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.root = Path(directory.name)
        template = self.root / ".local/share/godot/export_templates/4.7.2.stable"
        template.mkdir(parents=True)
        (template / "linux_release.x86_64").touch()
        self.script = self.root / "Tools/build/build_linux.sh"
        self.script.parent.mkdir(parents=True)
        shutil.copyfile(Path(__file__).with_name(self.script.name), self.script)
        self.godot = self.root / "engine"
        self.godot.write_text(r"""#!/usr/bin/env bash
set -eu
if [[ $1 == --headless && $2 == --version ]]; then
    echo '4.7.2.stable.custom_build.test'
    exit 0
fi
printf '%b\n' "$DIAGNOSTIC" >&2
if [[ "$OUTPUT_MODE" == "none" ]]; then exit "$EXPORT_RC"; fi
cat >"${!#}" <<'PLAYER'
#!/usr/bin/env bash
if [[ "$OUTPUT_MODE" != no_engine ]]; then echo 'Godot Engine v4.7.2'; fi
if [[ "$OUTPUT_MODE" != no_boot ]]; then echo 'UNDERWORLD: GameBoot'; fi
if [[ "$OUTPUT_MODE" == signal ]]; then kill -TERM "$$"; fi
if [[ "$OUTPUT_MODE" == script_error ]]; then echo 'SCRIPT ERROR: failed to load' >&2; fi
exit "$SMOKE_RC"
PLAYER
output="${!#}"
case "$OUTPUT_MODE" in
  missing) ;;
  empty_binary) : >"$output"; printf "test PCK" >"${output%.*}.pck" ;;
  empty) : >"${output%.*}.pck" ;;
  *) printf "test PCK" >"${output%.*}.pck" ;;
esac
exit "$EXPORT_RC"
""")
        self.godot.chmod(0o700)

    def check_build(self, expected, *args, diagnostic="", sabotage="", export=0, smoke=0, output_mode="complete"):
        env = dict(os.environ, HOME=str(self.root), GODOT=str(self.godot),
                   DIAGNOSTIC=diagnostic, EXPORT_RC=str(export), SMOKE_RC=str(smoke),
                   UW_BUILD_SABOTAGE=sabotage, OUTPUT_MODE=output_mode)
        result = subprocess.run(["bash", self.script, *args], env=env, text=True,
                                capture_output=True, timeout=10)
        self.assertEqual(result.returncode, expected, result.stdout + result.stderr)
        self.assertEqual("build_linux: OK" in result.stdout, expected == 0)
        return result

    def test_clean_build(self):
        self.check_build(0, diagnostic="WARNING: test")

    def test_export_errors_before_smoke(self):
        for kind in ("ERROR", "SCRIPT ERROR", "USER ERROR"):
            with self.subTest(kind=kind):
                self.check_build(6, "--no-run", diagnostic=rf"\033[31m{kind}: bad resource\033[0m")
                self.assertIn("bad resource", (self.root / "Builds/linux/export.log").read_text())

    def test_player_failures(self):
        for mode, status in (("no_engine", 7), ("no_boot", 8), ("signal", 143), ("script_error", 6)):
            with self.subTest(mode=mode):
                self.check_build(status, output_mode=mode)

    def test_export_errors_with_smoke_enabled(self):
        for kind in ("ERROR", "SCRIPT ERROR", "USER ERROR"):
            with self.subTest(kind=kind):
                self.check_build(6, diagnostic=f"{kind}: broken resource")
                self.assertFalse((self.root / "Builds/linux/smoke.log").exists())

    def test_export_only(self):
        self.check_build(0, "--no-run", smoke=42)
        self.assertFalse((self.root / "Builds/linux/smoke.log").exists())
        self.check_build(5, "--no-run", output_mode="empty_binary")

    def test_exit_codes(self):
        self.check_build(23, export=23)
        self.check_build(42, smoke=42)

    def test_stale_outputs_cannot_pass(self):
        self.check_build(0)
        self.check_build(5, "--no-run", output_mode="none")
        self.assertFalse((self.root / "Builds/linux/smoke.log").exists())

    def test_missing_or_empty_pck(self):
        for mode in ("missing", "empty"):
            with self.subTest(mode=mode):
                self.check_build(5, "--no-run", output_mode=mode)

    def test_controls(self):
        self.check_build(6, sabotage="export")
        self.check_build(6, sabotage="1")


if __name__ == "__main__":
    unittest.main()
