"""Tests for staging an app and packing its bundle. Run: python3 -m unittest discover tests"""
import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import bundle  # noqa: E402
import stage  # noqa: E402

MAIN = "import SwiftUI\n@main struct Demo: App { var body: some Scene { WindowGroup { Text(\"Hi\") } } }\n"


class StageTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        root = Path(folder.name)
        self.source, self.package, self.vendor = root / "app", root / "package", root / "vendor"
        self.write(self.vendor / "Package.swift", '        .library(name: "SwiftUI", targets: ["SwiftUI"]),\n        .library(name: "Charts", targets: ["Charts"]),\n')
        self.write(self.vendor / "Packages/Shadows/Package.swift", '        .library(name: "Foundation", targets: ["Foundation"]),\n')
        self.write(self.vendor / "Packages/UIKitWeb/Package.swift", '        .library(name: "UIKit", targets: ["UIKit"]),\n')
        self.write(self.vendor / "scripts/ios-conditions.py", 'def rewrite(text):\n    return text.replace("os(iOS)", "true")\n')
        self.write(self.source / "Demo.swift", MAIN)

    def write(self, path, text):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def stage(self, **settings):
        app = stage.App(id="demo", name="Demo", module="Demo", source=self.source, **settings)
        return stage.stage(app, self.vendor, self.package)

    def test_copies_code_and_keeps_the_original(self):
        self.write(self.source / "Views/Extra.swift", "#if os(iOS)\nlet phone = true\n#endif\n")
        self.stage()
        self.assertIn("#if true", (self.package / "Sources/Demo/Views/Extra.swift").read_text())
        self.assertIn("#if os(iOS)", (self.source / "Views/Extra.swift").read_text())

    def test_links_only_the_frameworks_the_app_imports(self):
        self.stage()
        self.assertNotIn('"Charts"', (self.package / "Package.swift").read_text())
        self.write(self.source / "Plot.swift", "import Charts\n")
        self.stage()
        self.assertIn('.product(name: "Charts", package: "SwiftUIWeb")', (self.package / "Package.swift").read_text())

    def test_names_imports_that_cannot_work(self):
        self.write(self.source / "Store.swift", "import FirebaseFirestore\n")
        with self.assertRaisesRegex(stage.StageError, "FirebaseFirestore"):
            self.stage()
        self.stage(exclude=["Store.swift"])

    def test_adds_only_the_stand_ins_an_app_asks_for(self):
        self.stage()
        self.assertFalse((self.package / "Sources/Demo/Compat").exists())
        self.stage(compat=["NSExpression"])
        self.assertTrue((self.package / "Sources/Demo/Compat/NSExpression.swift").exists())
        with self.assertRaisesRegex(stage.StageError, "Missing"):
            self.stage(compat=["Missing"])

    def test_needs_exactly_one_entry_point(self):
        self.write(self.source / "Widget.swift", MAIN)
        with self.assertRaisesRegex(stage.StageError, "found 2"):
            self.stage()

    def test_sorts_assets_from_resources_and_skips_previews(self):
        self.write(self.source / "Assets.xcassets/Contents.json", "{}")
        self.write(self.source / "Fonts/Bungee.otf", "font")
        self.write(self.source / "words.json", "[]")
        self.write(self.source / "Preview Content/Sample.swift", "import Nothing\n")
        self.stage()
        self.assertTrue((self.package / "Assets/Assets.xcassets/Contents.json").exists())
        self.assertTrue((self.package / "Assets/Fonts/Bungee.otf").exists())
        self.assertTrue((self.package / "Sources/Demo/Resources/words.json").exists())
        self.assertIn("resources:", (self.package / "Package.swift").read_text())
        self.assertFalse(list(self.package.rglob("Sample.swift")))

    def test_deleted_files_leave_the_package_and_unchanged_ones_keep_their_time(self):
        self.write(self.source / "Old.swift", "let old = 1\n")
        self.stage()
        kept = self.package / "Sources/Demo/Demo.swift"
        before = kept.stat().st_mtime_ns
        (self.source / "Old.swift").unlink()
        self.stage()
        self.assertFalse((self.package / "Sources/Demo/Old.swift").exists())
        self.assertEqual(kept.stat().st_mtime_ns, before)


class BundleTests(unittest.TestCase):
    def test_packs_what_the_player_needs(self):
        with tempfile.TemporaryDirectory() as folder:
            built, target = Path(folder) / "built", Path(folder) / "demo.swiftweb"
            (built / "assets").mkdir(parents=True)
            for name in ("index.js", "index.d.ts", "Demo.wasm", "package.json", "assets/manifest.js"):
                (built / name).write_text(name)
            info = bundle.write(built, target, {"id": "demo", "name": "Demo"})
            with zipfile.ZipFile(target) as archive:
                self.assertEqual(sorted(archive.namelist()), ["Demo.wasm", "assets/manifest.js", "bundle.json", "index.js"])
                self.assertEqual(json.loads(archive.read("bundle.json")), info)
            self.assertEqual(info["wasm"], "Demo.wasm")
            again = bundle.write(built, target, {"id": "demo", "name": "Demo"})
            self.assertEqual(again["version"], info["version"])
            (built / "Demo.wasm").write_text("changed")
            self.assertNotEqual(bundle.write(built, target, {"id": "demo", "name": "Demo"})["version"], info["version"])


if __name__ == "__main__":
    unittest.main()
