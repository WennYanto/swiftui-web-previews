"""Builds a small app with our engine and operates its controls. Needs Node and the Swift toolchain."""
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import stage  # noqa: E402
import swift_build  # noqa: E402

CONTROLS = ROOT / "tests/controls"
WORK = ROOT / ".work/controls-test"


class ControlsTests(unittest.TestCase):
    def test_controls_respond(self):
        app = stage.App(id="controls-test", name="Controls test", module="ControlsTest", source=CONTROLS)
        stage.stage(app, WORK / "package")
        wasm = WORK / "ControlsTest.wasm"
        swift_build.build(WORK / "package", app.module, wasm)
        result = subprocess.run(["node", str(CONTROLS / "run.mjs"), str(wasm)], text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)


if __name__ == "__main__":
    unittest.main()
