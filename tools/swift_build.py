"""Compiles a staged package to WebAssembly, using the official Swift toolchain."""
import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
VERSION = (ROOT / ".swift-version").read_text().strip()


class CompileError(Exception):
    pass


def _swift(package: Path, *options, capture=False):
    # swiftly picks the version in .swift-version. Xcode's own Swift can't build for WebAssembly.
    swiftly = Path(os.environ.get("SWIFTLY_BIN_DIR", Path.home() / ".swiftly/bin")) / "swift"
    if not swiftly.exists():
        raise CompileError("run ./setup.sh first")
    command = [swiftly, "build", "-c", "release", "--swift-sdk", f"swift-{VERSION}-RELEASE_wasm", *options]
    return subprocess.run(command, cwd=package, text=True, stdout=subprocess.PIPE if capture else None)


def build(package: Path, module: str, output: Path):
    """Writes the finished .wasm file to `output`."""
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
