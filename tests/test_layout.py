"""Lays out the same views with Apple's SwiftUI and with ours, and compares every frame. Needs a Mac with Xcode."""
import json
import platform
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import stage  # noqa: E402
import swift_build  # noqa: E402

LAYOUT = ROOT / "tests/layout"
WORK = ROOT / ".work/layout-test"


def frames(*command) -> dict:
    result = json.loads(subprocess.run(command, check=True, stdout=subprocess.PIPE).stdout)
    # Rounded, because the last digits of a sum depend on its order. A probe can be used more than once.
    return {name: sorted({tuple(round(value, 2) + 0 for value in frame) for frame in all}) for name, all in result.items()}


def apple() -> dict:
    program = WORK / "apple"
    WORK.mkdir(parents=True, exist_ok=True)
    subprocess.run(["xcrun", "swiftc", "-parse-as-library", *map(str, (LAYOUT / "apple").glob("*.swift")),
                    *map(str, (LAYOUT / "shared").glob("*.swift")), "-o", str(program)], check=True)
    return frames(str(program))


def ours() -> dict:
    app = stage.App(id="layout-test", name="Layout test", module="LayoutTest", source=LAYOUT / "shared", entry=LAYOUT / "ours")
    stage.stage(app, WORK / "package")
    wasm = WORK / "LayoutTest.wasm"
    swift_build.build(WORK / "package", app.module, wasm)
    return frames("node", str(LAYOUT / "run.mjs"), str(wasm))


@unittest.skipUnless(platform.system() == "Darwin", "Apple's SwiftUI needs a Mac")
class LayoutTests(unittest.TestCase):
    maxDiff = None

    def test_puts_every_view_where_apple_does(self):
        expected, actual = apple(), ours()
        self.assertGreater(len(expected), 50)
        self.assertEqual(expected.keys(), actual.keys())
        for name in expected:
            with self.subTest(name):
                self.assertEqual(actual[name], expected[name])


if __name__ == "__main__":
    unittest.main()
