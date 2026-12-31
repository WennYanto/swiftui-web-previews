"""Packs a built app into a `.swiftweb` file: a zip the player can load.

    bundle.json      what the player needs to know (see `write`)
    index.js, …      the JavaScript loader that PackageToJS generates
    <Module>.wasm    the compiled app
    assets/          images, colours and fonts
"""
import hashlib
import json
import zipfile
from pathlib import Path

FORMAT = 1
LEFT_OUT_SUFFIXES = (".d.ts", ".map")
LEFT_OUT_NAMES = {"package.json", "package-lock.json"}


def _included(built: Path):
    for path in sorted(built.rglob("*")):
        relative = path.relative_to(built)
        if not path.is_file() or path.name.startswith(".") or "node_modules" in relative.parts:
            continue
        if path.name.endswith(LEFT_OUT_SUFFIXES) or path.name in LEFT_OUT_NAMES:
            continue
        yield path, relative.as_posix()


def write(built: Path, target: Path, details: dict) -> dict:
    files = list(_included(built))
    wasm = [name for _, name in files if name.endswith(".wasm")]
    if len(wasm) != 1 or not any(name == "index.js" for _, name in files):
        raise ValueError(f"unexpected build output in {built}: wasm files {wasm}")

    digest = hashlib.sha256()
    for path, name in files:
        digest.update(name.encode() + b"\0" + hashlib.sha256(path.read_bytes()).digest())
    info = {"format": FORMAT, **details, "version": digest.hexdigest()[:16],
            "wasm": wasm[0], "wasmBytes": (built / wasm[0]).stat().st_size}

    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.with_suffix(".partial")
    with zipfile.ZipFile(partial, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        archive.writestr("bundle.json", json.dumps(info, indent=2))
        for path, name in files:
            archive.write(path, name)
    partial.replace(target)
    return info
