"""Compiles a staged package to WebAssembly, using the official Swift toolchain."""
import json
import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION = (ROOT / ".swift-version").read_text().strip()

SWIFTLY = Path(os.environ.get("SWIFTLY_BIN_DIR", Path.home() / ".swiftly/bin"))


class CompileError(Exception):
    pass


def _swift(package: Path, *options, capture=False):
    # swiftly picks the version in .swift-version. Xcode's own Swift can't build for WebAssembly.
    swift = SWIFTLY / "swift"
    if not swift.exists():
        raise CompileError("run ./setup.sh first")
    command = [swift, "build", "-c", "release", "--swift-sdk", f"swift-{VERSION}-RELEASE_wasm", *options]
    return subprocess.run(command, cwd=package, text=True, stdout=subprocess.PIPE if capture else None)


def build_macros():
    """Compiles engine/Macros for the Mac, where the compiler runs them. The parser they need comes with Swift."""
    source = ROOT / "engine/Macros/Macros.swift"
    library = ROOT / ".work/libEngineMacros.dylib"
    if library.exists() and library.stat().st_mtime > source.stat().st_mtime:
        return
    library.parent.mkdir(exist_ok=True)
    info = subprocess.run([SWIFTLY / "swift", "-print-target-info"], cwd=ROOT, text=True, stdout=subprocess.PIPE).stdout
    compiler = Path(json.loads(info)["paths"]["runtimeResourcePath"]).parent.parent
    host = compiler / "lib/swift/host"
    sdk = subprocess.run(["xcrun", "--show-sdk-path"], text=True, stdout=subprocess.PIPE).stdout.strip()
    command = [compiler / "bin/swiftc", "-O", "-emit-library", "-module-name", "EngineMacros", "-sdk", sdk, "-I", host, "-L", host,
               "-lSwiftSyntax", "-lSwiftSyntaxMacros", "-lSwiftSyntaxBuilder", "-Xlinker", "-rpath", "-Xlinker", host,
               source, "-o", library]
    if subprocess.run(command).returncode != 0:
        raise CompileError("the engine's macros did not compile")


def build(package: Path, module: str, output: Path):
    """Writes the finished .wasm file to `output`."""
    build_macros()
    if _swift(package).returncode != 0:
        raise CompileError(f"{module} did not compile. The first `error:` above is the place to start.")
    built = Path(_swift(package, "--show-bin-path", capture=True).stdout.strip()) / f"{module}.wasm"
    output.parent.mkdir(parents=True, exist_ok=True)
    optimizer = shutil.which("wasm-opt")  # optional: makes the download about a quarter smaller
    if optimizer:
        command = [optimizer, "-Oz", "--strip-producers", str(built), "-o", str(output)]
        if subprocess.run(command).returncode != 0:
            raise CompileError("wasm-opt failed; its message is above")
    else:
        shutil.copyfile(built, output)
