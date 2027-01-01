#!/usr/bin/env python3
"""Builds iOS apps for the browser and chooses which ones the site offers.

    ./preview.py list                 the apps in previews.json and their state
    ./preview.py build <id>           compile an app to dist/<id>.swiftweb
    ./preview.py publish <id>         put a built app in the site's library
    ./preview.py unpublish <id>       take it out again
    ./preview.py serve [port]         run the site on this Mac

`publish` only changes files under site/. Nothing is online until they are pushed.
"""
import argparse
import functools
import http.server
import json
import shutil
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(ROOT / "tools"))
import bundle  # noqa: E402
import stage  # noqa: E402
import swift_build  # noqa: E402
import web_build  # noqa: E402

WORK, DIST = ROOT / ".work", ROOT / "dist"
SITE = ROOT / "site"
LIBRARY = SITE / "apps/index.json"


def load_apps() -> dict:
    entries = json.loads((ROOT / "previews.json").read_text())["apps"]
    paths = ("source", "entry", "strings")

    def resolved(settings):
        return {key: (ROOT / value).resolve() if key in paths else value for key, value in settings.items()}

    apps = [stage.App(**resolved(entry)) for entry in entries]
    for app in apps:
        app.modules = {name: stage.Module(**resolved(settings)) for name, settings in app.modules.items()}
    return {app.id: app for app in apps}


def load_library() -> list:
    return json.loads(LIBRARY.read_text())["apps"] if LIBRARY.exists() else []


def save_library(entries: list):
    LIBRARY.parent.mkdir(parents=True, exist_ok=True)
    LIBRARY.write_text(json.dumps({"apps": sorted(entries, key=lambda e: e["name"].lower())}, indent=2) + "\n")


def build(app):
    package = WORK / app.id
    imports = stage.stage(app, package)
    files = web_build.build(stage.ENGINE / "web", WORK / "web")
    print(f"{app.name}: imports {', '.join(sorted(imports))}", flush=True)
    started = time.monotonic()
    wasm = package / "out" / f"{app.module}.wasm"
    swift_build.build(package, app.module, wasm)
    files |= {wasm.name: wasm, "strings.json": package / "strings.json"}
    target = DIST / f"{app.id}.swiftweb"
    info = bundle.write(files, target, {
        "id": app.id, "name": app.name, "credit": app.credit, "link": app.link, "orientation": app.orientation, "keys": app.keys})
    print(f"Built {target} in {time.monotonic() - started:.0f}s: "
          f"{target.stat().st_size / 1e6:.1f} MB to download, {info['wasmBytes'] / 1e6:.1f} MB unpacked")


def publish(app):
    built = DIST / f"{app.id}.swiftweb"
    if not built.exists():
        raise stage.StageError(f"build it first: ./preview.py build {app.id}")
    import zipfile
    with zipfile.ZipFile(built) as archive:
        info = json.loads(archive.read("bundle.json"))
    LIBRARY.parent.mkdir(parents=True, exist_ok=True)
    shutil.copyfile(built, LIBRARY.parent / built.name)
    entry = {k: info[k] for k in ("id", "name", "version", "credit", "link")}
    entry |= {"file": built.name, "bytes": built.stat().st_size}
    save_library([e for e in load_library() if e["id"] != app.id] + [entry])
    print(f"{app.name} is in the site's library. Commit and push to put it online.")


def unpublish(app_id):
    (LIBRARY.parent / f"{app_id}.swiftweb").unlink(missing_ok=True)
    save_library([e for e in load_library() if e["id"] != app_id])
    print(f"{app_id} is out of the site's library.")


def show(apps):
    published = {e["id"] for e in load_library()}
    for app in apps.values():
        state = "published" if app.id in published else "built" if (DIST / f"{app.id}.swiftweb").exists() else "not built"
        print(f"{app.id:24} {state:10} {app.source}")


def serve(port):
    handler = functools.partial(http.server.SimpleHTTPRequestHandler, directory=str(SITE))
    print(f"http://localhost:{port}/", flush=True)
    http.server.ThreadingHTTPServer(("127.0.0.1", port), handler).serve_forever()


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    commands = parser.add_subparsers(dest="command", required=True)
    commands.add_parser("list")
    commands.add_parser("serve").add_argument("port", nargs="?", type=int, default=8080)
    for name in ("build", "publish", "unpublish"):
        commands.add_parser(name).add_argument("id")
    args = parser.parse_args()

    if args.command == "serve":
        return serve(args.port)
    apps = load_apps()
    if args.command == "list":
        return show(apps)
    if args.command == "unpublish":
        return unpublish(args.id)
    if args.id not in apps:
        raise stage.StageError(f"no app '{args.id}' in previews.json. Known: {', '.join(apps)}")
    build(apps[args.id]) if args.command == "build" else publish(apps[args.id])


if __name__ == "__main__":
    try:
        main()
    except (stage.StageError, swift_build.CompileError, web_build.WebError, ValueError) as error:
        sys.exit(f"error: {error}")
    except KeyboardInterrupt:
        pass
