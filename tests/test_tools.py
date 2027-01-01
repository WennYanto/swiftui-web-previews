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
import web_build  # noqa: E402

MAIN = "import SwiftUI\n\n@main struct Demo: App { var body: some Scene { WindowGroup { Text(\"Hi\") } } }\n"


class StageTests(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.root = Path(folder.name)
        self.source, self.package = self.root / "app", self.root / "package"
        self.write(self.source / "Demo.swift", MAIN)

    def write(self, path, text):
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(text)

    def stage(self, **settings):
        return stage.stage(stage.App(id="demo", name="Demo", module="Demo", source=self.source, **settings), self.package)

    def staged(self):
        folder = self.package / "Sources/Demo"
        return sorted(path.relative_to(folder).as_posix() for path in folder.rglob("*.swift"))

    def test_copies_code_and_keeps_the_original(self):
        original = "#if os(iOS) && !DEBUG\nlet phone = \"os(iOS)\"\n#elseif os( iOS )\n#endif\n"
        self.write(self.source / "Views/Extra.swift", original)
        self.stage()
        self.assertEqual((self.package / "Sources/Demo/Views/Extra.swift").read_text(),
                         "#if true && !DEBUG\nlet phone = \"os(iOS)\"\n#elseif true\n#endif\n")
        self.assertEqual((self.source / "Views/Extra.swift").read_text(), original)

    def test_names_imports_that_cannot_work(self):
        self.write(self.source / "Store.swift", "import FirebaseFirestore\nimport MapKit\n")
        with self.assertRaisesRegex(stage.StageError, "FirebaseFirestore, MapKit"):
            self.stage()
        self.stage(exclude=["Store.swift"])

    def test_takes_one_screen_of_a_larger_app(self):
        self.write(self.source / "Views/Screen.swift", "import SwiftUI\n")
        self.write(self.source / "Other.swift", "import Nothing\n")
        self.write(self.root / "entry/Main.swift", MAIN)
        self.stage(files=["Views/Screen.swift"], entry=self.root / "entry")
        self.assertEqual(self.staged(), ["Entry/Main.swift", "Views/Screen.swift"])
        with self.assertRaisesRegex(stage.StageError, "Views/Gone.swift"):
            self.stage(files=["Views/Screen.swift", "Views/Gone.swift"], entry=self.root / "entry")

    def test_builds_the_other_modules_an_app_imports(self):
        self.write(self.root / "models/Post.swift", "import Foundation\n")
        self.write(self.source / "Store.swift", "import Models\nimport Tracking\n")
        self.stage(modules={"Tracking": stage.Module(), "Models": stage.Module(source=self.root / "models", isolation="MainActor")})
        sources = self.package / "Sources"
        self.assertEqual((sources / "Models/Post.swift").read_text(), "import SmallFoundation\n")
        self.assertTrue((sources / "Tracking/Empty.swift").exists())
        manifest = (self.package / "Package.swift").read_text()
        self.assertIn('"Tracking", "Models"]', manifest)
        self.assertEqual(manifest.count(".defaultIsolation(MainActor.self)"), 1)

    def test_needs_exactly_one_entry_point(self):
        self.write(self.source / "Widget.swift", MAIN)
        with self.assertRaisesRegex(stage.StageError, "found 2"):
            self.stage()

    def test_keeps_the_translations_that_the_code_uses(self):
        def entry(text):
            return {"localizations": {"en": {"stringUnit": {"state": "translated", "value": text}}}}
        catalog = self.root / "Localizable.xcstrings"
        self.write(catalog, json.dumps({"strings": {"home.title": entry("Home"), "unused": entry("No"), "home.empty": {}}}))
        self.write(self.source / "Home.swift", 'let keys = ["home.title", "home.empty"]\n')
        self.stage(strings=catalog)
        self.assertEqual(json.loads((self.package / "strings.json").read_text()), {"home.title": "Home"})

    def test_deleted_files_leave_the_package_and_unchanged_ones_keep_their_time(self):
        self.write(self.source / "Old.swift", "let old = 1\n")
        self.stage()
        kept = self.package / "Sources/Demo/Demo.swift"
        before = kept.stat().st_mtime_ns
        (self.source / "Old.swift").unlink()
        self.stage()
        self.assertEqual(self.staged(), ["Demo.swift"])
        self.assertEqual(kept.stat().st_mtime_ns, before)


class BundleTests(unittest.TestCase):
    def test_packs_what_the_player_needs(self):
        with tempfile.TemporaryDirectory() as folder:
            files = {name: Path(folder) / name for name in ("index.js", "wasi.js", "Demo.wasm", "strings.json")}
            for name, path in files.items():
                path.write_text(name)
            target = Path(folder) / "demo.swiftweb"
            details = {"id": "demo", "name": "Demo"}
            info = bundle.write(files, target, details)
            with zipfile.ZipFile(target) as archive:
                self.assertEqual(sorted(archive.namelist()), sorted([*files, "bundle.json"]))
                self.assertEqual(json.loads(archive.read("bundle.json")), info)
            self.assertEqual(info["wasm"], "Demo.wasm")
            self.assertEqual(bundle.write(files, target, details)["version"], info["version"])
            files["Demo.wasm"].write_text("changed")
            self.assertNotEqual(bundle.write(files, target, details)["version"], info["version"])
            with self.assertRaises(ValueError):
                bundle.write({"index.js": files["index.js"]}, target, details)


class WebTests(unittest.TestCase):
    def test_compiles_the_page_code(self):
        with tempfile.TemporaryDirectory() as folder:
            files = web_build.build(stage.ENGINE / "web", Path(folder) / "web")
            self.assertEqual(sorted(files), ["audio.js", "index.js", "keys.js", "scene.js", "wasi.js"])
            code = files["index.js"].read_text()
            self.assertIn('from "./keys.js"', code)
            self.assertNotIn("SwiftApp", code)

    def test_says_when_the_code_is_wrong(self):
        with tempfile.TemporaryDirectory() as folder:
            (Path(folder) / "index.ts").write_text("const a: = 1;")
            with self.assertRaisesRegex(web_build.WebError, "doesn't compile"):
                web_build.build(Path(folder), Path(folder) / "out")


if __name__ == "__main__":
    unittest.main()
