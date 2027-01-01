"""Packs a built app into a `.swiftweb` file: a zip the player can load.

    bundle.json          what the player needs to know (see `write`)
    index.js, wasi.js    the engine's side of the page, compiled from engine/web
    <Module>.wasm        the compiled app
    strings.json         its texts
"""
import hashlib
import json
import zipfile
from pathlib import Path

FORMAT = 2  # also in site/js/bundle.js


def write(files: dict, target: Path, details: dict) -> dict:
    """`files` maps names in the bundle to paths on disk."""
    wasm = [name for name in files if name.endswith(".wasm")]
    if len(wasm) != 1 or "index.js" not in files:
        raise ValueError(f"a bundle needs index.js and one .wasm file, not {sorted(files)}")

    digest = hashlib.sha256()
    for name, path in sorted(files.items()):
        digest.update(name.encode() + b"\0" + hashlib.sha256(path.read_bytes()).digest())
    info = {"format": FORMAT, **details, "version": digest.hexdigest()[:16],
            "wasm": wasm[0], "wasmBytes": files[wasm[0]].stat().st_size}

    target.parent.mkdir(parents=True, exist_ok=True)
    partial = target.with_suffix(".partial")
    with zipfile.ZipFile(partial, "w", zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
        archive.writestr("bundle.json", json.dumps(info, indent=2))
        for name, path in sorted(files.items()):
            archive.write(path, name)
    partial.replace(target)
    return info
