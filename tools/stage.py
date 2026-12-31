"""Turns part of an iOS project into a Swift package that builds for the browser.

The original project is only ever read. Its files are copied into a work folder:

    Package.swift                 generated; depends on nothing but engine/
    Sources/<Module>/**.swift     the app's code, with `#if os(iOS)` read as true
    strings.json                  the English translations the code uses
"""
import fnmatch
import json
import re
from dataclasses import dataclass, field
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ENGINE = ROOT / "engine"
MACROS = ROOT / ".work/libEngineMacros.dylib"      # made by swift_build.py
SKIPPED_FOLDERS = {".git", ".build", "DerivedData", "Pods", "Preview Content", "xcuserdata"}

# Modules that come with Swift itself. Foundation is read as the engine's SmallFoundation: all of it would add
# about 10 MB to every download.
SDK_MODULES = {"Swift", "Observation", "Synchronization", "RegexBuilder", "_Concurrency"}

IMPORT = re.compile(
    r"^\s*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|package|internal|fileprivate|private)\s+)?"
    r"import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?(\w+)", re.M)
FOUNDATION = re.compile(r"^(\s*(?:\w+\s+)?import\s+)Foundation\b(?!\.)", re.M)
PREVIEW = re.compile(r"^#Preview\b.*?^\}\n?", re.M | re.S)      # they are for Xcode
CONDITION = re.compile(r"^[ \t]*#(?:if|elseif)\b.*$", re.M)


class StageError(Exception):
    """A problem with the app or its settings that the user can act on."""


@dataclass
class Module:
    """One Swift module: files from the original project, our own, or neither (then `import` just works)."""
    source: Path = None
    files: list = field(default_factory=list)     # patterns relative to `source`; empty means every Swift file
    exclude: list = field(default_factory=list)   # patterns to leave out
    entry: Path = None                            # our own files: a stand-in, or the @main file for one screen of an app
    edits: dict = field(default_factory=dict)     # code to replace in our copy, for example where `Int` needs 64 bits
    swift: str = "5"
    isolation: str = ""                           # "MainActor" when the original target has that setting
    approachable: bool = False                    # the original target has "Approachable Concurrency" on


@dataclass
class App(Module):
    id: str = ""
    name: str = ""
    module: str = ""                              # a Swift identifier
    modules: dict = field(default_factory=dict)   # the app's other modules, each before those that import it
    strings: Path = None                          # the app's .xcstrings file
    orientation: str = "portrait"                 # how the phone is held: "portrait" or "landscape"
    keys: dict = field(default_factory=dict)      # what keys on a keyboard do; see engine/web/keys.js
    credit: str = ""
    link: str = ""


def engine_modules() -> set:
    return set(re.findall(r'^\s*\.library\(name: "(\w+)"', (ENGINE / "Package.swift").read_text(), re.M))


def source_files(module: Module):
    """The module's Swift files, as pairs of a path and where it goes in the package."""
    def matches(relative, patterns):
        return any(fnmatch.fnmatch(relative.as_posix(), pattern) for pattern in patterns)

    if module.source and not module.source.is_dir():
        raise StageError(f"source folder not found: {module.source}")
    unused = set(module.files)
    for path in sorted(module.source.rglob("*.swift")) if module.source else []:
        relative = path.relative_to(module.source)
        if not path.is_file() or SKIPPED_FOLDERS & set(relative.parts) or matches(relative, module.exclude):
            continue
        if module.files and not matches(relative, module.files):
            continue
        unused -= {pattern for pattern in unused if matches(relative, [pattern])}
        yield path, relative
    if unused:
        raise StageError(f"no file in {module.source} matches: {', '.join(sorted(unused))}")
    if module.entry:
        for path in sorted(module.entry.glob("*.swift")):
            yield path, Path("Entry") / path.name


def read_as_ios(code: str) -> str:
    """Makes `#if os(iOS)` true, which the compiler says is WASI, imports the small Foundation, and drops Xcode's previews."""
    code = PREVIEW.sub("", FOUNDATION.sub(r"\1SmallFoundation", code))
    return CONDITION.sub(lambda line: re.sub(r"\bos\(\s*iOS\s*\)", "true", line.group()), code)


def english(catalog: Path, code: str) -> dict:
    """The translations whose key appears in the code. Plural forms are not supported yet."""
    found = {}
    for key, entry in json.loads(catalog.read_text())["strings"].items():
        value = entry.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value")
        if value is not None and json.dumps(key, ensure_ascii=False) in code:
            found[key] = value
    return found


def _target(kind: str, name: str, module: Module, uses: list, extra: str = "") -> str:
    settings = [f".swiftLanguageMode(.v{module.swift})"]
    if module.isolation:
        settings.append(f".defaultIsolation({module.isolation}.self)")
    if module.approachable:
        settings += [f'.enableUpcomingFeature("{name}")' for name in ("NonisolatedNonsendingByDefault", "InferIsolatedConformances")]
    settings.append(f'.unsafeFlags(["-load-plugin-library", {json.dumps(str(MACROS))}])')
    dependencies = [f'.product(name: "{product}", package: "engine")' for product in sorted(engine_modules())]
    dependencies += [f'"{other}"' for other in uses]
    return f"""    .{kind}(
      name: "{name}",
      dependencies: [{", ".join(dependencies)}],
      swiftSettings: [{", ".join(settings)}]{extra}
    ),
"""


def manifest(app: App) -> str:
    names = list(app.modules)
    targets = "".join(_target("target", name, app.modules[name], names[:index]) for index, name in enumerate(names))
    targets += _target("executableTarget", app.module, app, names, """,
      linkerSettings: [.unsafeFlags([
        // The page keeps calling the app after `main` has returned.
        "-Xclang-linker", "-mexec-model=reactor", "-Xlinker", "--export=__main_argc_argv",
        // No debug information, and room for deep view trees: the usual stack is only 64 KB.
        "-Xlinker", "--strip-debug", "-Xlinker", "-z", "-Xlinker", "stack-size=8388608",
      ])]""")
    return f"""// swift-tools-version: 6.2
// Generated by tools/stage.py for {app.name}. Edits here are overwritten.
import PackageDescription

let package = Package(
  name: "{app.module}",
  dependencies: [.package(path: {json.dumps(str(ENGINE))})],
  targets: [
{targets}  ]
)
"""


def _write_if_changed(path: Path, text: str):
    """Unchanged files keep their timestamp, so the next build is incremental."""
    if path.exists() and path.read_text() == text:
        return
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def stage(app: App, package: Path) -> set:
    """Writes the package and returns the modules the app imports."""
    code, imports, entry_points = {}, set(), []
    for name, module in {**app.modules, app.module: app}.items():
        folder = package / "Sources" / name
        files = list(source_files(module))
        edits = dict(module.edits)
        if not files:
            code[folder / "Empty.swift"] = "// Nothing from this module is needed. It exists so that files that import it compile.\n"
        for path, relative in files:
            text = path.read_text()
            for old in [old for old in edits if old in text]:
                text = text.replace(old, edits.pop(old))
            text = read_as_ios(text)
            code[folder / relative] = text
            imports.update(IMPORT.findall(text))
            if re.search(r"^\s*@main\b", text, re.M):
                entry_points.append(relative.as_posix())
        if edits:
            raise StageError(f"{name} no longer has the code to edit: {', '.join(edits)}")

    if len(entry_points) != 1:
        raise StageError(f"expected one @main entry point, found {len(entry_points)}: {entry_points}. "
                         "Narrow `files`, or add an `entry` folder that opens one screen.")
    unknown = sorted(imports - engine_modules() - SDK_MODULES - {app.module, *app.modules})
    if unknown:
        raise StageError("the engine doesn't have these modules yet: " + ", ".join(unknown) + ".")

    for path, text in code.items():
        _write_if_changed(path, text)
    _write_if_changed(package / "Package.swift", manifest(app))
    strings = english(app.strings, "\n".join(code.values())) if app.strings else {}
    _write_if_changed(package / "strings.json", json.dumps(strings, indent=2, ensure_ascii=False) + "\n")

    # Drop files that the app no longer has.
    for path in (package / "Sources").rglob("*"):
        if path.is_file() and path not in code:
            path.unlink()
    return imports
