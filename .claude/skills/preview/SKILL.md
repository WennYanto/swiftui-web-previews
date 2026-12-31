---
name: preview
description: Build one of the user's iOS apps or screens for the browser, extend our SwiftUI engine for it, or change which apps the preview site offers. Use for "add <app>", "build <app>", "publish <app>", "remove <app>", or "which apps are on the site".
---

# Previewing an iOS app in the browser

`preview.py` does the work; `previews.json` lists the apps. Run commands from the project root. `README.md` explains the engine
and lists what it supports.

The user wants this built by ourselves: don't add other projects' code or packages to `engine/`, `tools/` or `site/`.

## Add an app

1. Read the code: its imports, and the views and modifiers it uses. Check who owns it (`LICENSE`, `git remote -v`).
   For a large app, start with one screen that needs few other files.
2. Add an entry to `previews.json`. Required: `id` (lowercase, dashes), `name`, `module` (a Swift identifier),
   `source` (relative to the project). Optional: `files` and `exclude` (patterns relative to `source`), `entry` (a folder
   in `apps/` with the `@main` file, when showing one screen), `strings` (the `.xcstrings` file), `swift` ("5" or "6"),
   `isolation` ("MainActor", when the original target has that setting), `approachable` (true, when it has "Approachable
   Concurrency"), `orientation` ("landscape"), `keys` (what a keyboard does, for controls that need two fingers:
   `engine/web/keys.js`), `edits` (code to replace in our copy; only for `Int` arithmetic that needs 64 bits), `credit`, `link`.
   `modules` lists the app's other modules, each before those that import it, with the same settings; `{}` is an empty one.
   Preferences and server data can be simple in-memory stand-ins in `apps/<id>/`: this is only a preview.
3. `./preview.py build <id>` writes `dist/<id>.swiftweb`.
4. Run it in the player (`./preview.py serve`), upload the file, use it, and compare it with the same code in the iOS
   simulator. Report the differences.

## When a build fails

- An error in the app's code usually names something the engine lacks. Add it to `engine/`, behaving as Apple's does, and add
  a case to `tests/layout/shared/Cases.swift` if it affects layout. If it is large, tell the user first.
- "the engine doesn't have these modules yet": leave out files the screen can do without, or say it can't run here.
- It builds, but stops with "unreachable": often an `Int` that overflows, because it has 32 bits here. Use `edits`.
- Never edit the original project or `.work/` to get past an error.

## Publish or remove

`./preview.py publish <id>` and `./preview.py unpublish <id>` change files under `site/` only. Pushing (the commands are in
`README.md`) puts them on the public internet, where anyone can download the compiled app: confirm with the user which apps
go online before the push, and don't publish code whose licence or owner doesn't allow it.
