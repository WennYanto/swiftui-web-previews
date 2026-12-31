---
name: preview
description: Build one of the user's iOS apps for the browser, or change which apps the preview site offers. Use for "add <app>", "build <app>", "publish <app>", "remove <app>", or "which apps are on the site".
---

# Previewing an iOS app in the browser

`preview.py` does the work; `previews.json` lists the apps. Run commands from the project root.

## Add an app

1. Find the app target's folder: the one holding the `@main` file. Read its imports and check who owns the code
   (`LICENSE`, `git remote -v`).
2. Add an entry to `previews.json`. Required: `id` (lowercase, dashes), `name`, `module` (a Swift identifier), `source`
   (relative to the project). Optional: `exclude` (globs relative to `source`), `swift` ("5" or "6"), `traits`, `compat`,
   `credit`, `link`.
3. `./preview.py build <id>` writes `dist/<id>.swiftweb`.
4. Run it in the player (`./preview.py serve`), upload the file, and compare it with the iOS simulator.
   Report the differences.

## When a build fails

- "no browser version": the import has no SwiftUIWeb module. `exclude` files the app can do without; otherwise say
  the app can't run here.
- A compile error in the app's code: usually an API that SwiftUIWeb lacks. `Docs/support.json` in
  `.vendor/swiftui-web` lists what works.
- One small missing Foundation API can get a stand-in in `compat/`, which the app opts into with
  `"compat": ["NSExpression"]`. Match Apple's behaviour, test it against the real one, and tell the user it is there.
- Never edit the original project, `.vendor/` or `.work/` to get past an error. Tell the user what is missing.
- A trait is needed when the build says so (`Tools/Traits/traits.py` runs with each build):
  `"traits": {"SwiftUIWeb": ["CoreData"]}`.

## Publish or remove

`./preview.py publish <id>` and `./preview.py unpublish <id>` change files under `site/` only. Pushing (the commands are in
`README.md`) puts them on the public internet, where anyone can download the compiled app: confirm with the user which apps go online before
the push, and don't publish code whose licence or owner doesn't allow it.
