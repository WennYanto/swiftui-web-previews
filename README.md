# SwiftUI Previews

Runs SwiftUI iOS apps in the browser. Apps are compiled on a Mac, and a static page loads and runs them.

```
 iOS project ──▶ preview.py ──▶ icecubes-themes.swiftweb ──▶ the page ──▶ app in a phone frame
 (Swift source)  Swift compiler   WebAssembly + web/*.ts      unpacks it in the browser
                 + engine/
```

SwiftUI itself comes from `engine/`, written for this project. A build needs only the official Swift toolchain, and Node 22.18 or newer.
Node turns the TypeScript of `engine/web` into JavaScript by removing its types; no packages are installed.

The page can't run an `.ipa` or `.app`: those hold code for Apple's processors and frameworks. It needs the
`.swiftweb` file that `preview.py` builds from source.

## Use

```sh
./setup.sh                           # once: Swift toolchain and its WebAssembly SDK
./preview.py build icecubes-themes   # writes dist/icecubes-themes.swiftweb
./preview.py serve                   # http://localhost:8080, then upload the file
```

An uploaded app stays in that browser. To offer an app to every visitor, `./preview.py publish <id>` puts it in the
site's library; it goes online with the next push. `unpublish` reverses that.

Apps are listed in `previews.json`. In Claude Code, ask to "add", "publish" or "remove" an app (`.claude/skills/preview`).

The live page is the `gh-pages` branch, a copy of `site/`. After committing, update both:

```sh
git push origin main && git subtree push --prefix site origin gh-pages
```

## Layout

| Path | What it does |
|---|---|
| `engine/` | Our SwiftUI for the browser (below) |
| `apps/<id>/` | Our own files for an app of which we show only a part: its `@main` file and stand-ins |
| `preview.py`, `previews.json` | The commands, and the apps they know |
| `tools/stage.py` | Copies an app's source into a Swift package; never changes the original |
| `tools/swift_build.py`, `tools/bundle.py` | Compile the package, and pack it into a `.swiftweb` file |
| `site/` | The page, served as it is; no build step |
| `site/js/library.js`, `site/sw.js` | Store unpacked apps in the browser, and serve them to the app's frame |
| `site/runner.html` | Starts one app |

## The engine

An app's code is compiled against a module called `SwiftUI`, which is ours. The code stays as it is, except where an app's entry in
`previews.json` lists `edits`: `Int` has 32 bits here, so arithmetic that needs 64 has to say so. For each update:

1. `Core/View.swift` asks views for their `body` until only primitive views are left, and turns those into nodes.
   `Core/State.swift` keeps `@State` and the like, by each view's place in the tree.
2. `Core/Node.swift` lays the nodes out as SwiftUI does: the parent proposes a size, the child chooses one.
3. `Core/DrawingBoard.swift` sends the page a flat list of boxes. `web/index.ts` changes only the elements that differ.

`Core/Tasks.swift` runs Swift's tasks between the page's events. `Core/Runtime.swift` drives this and calls `onAppear` and `onChange`. The browser itself measures and draws text, scrolls,
and applies shadows and corners. The functions that cross between Swift and the page are in `Sources/CHost/include/CHost.h`.

Other modules that apps import are ours too. Each has only what the apps here use:

| Module | What it does |
|---|---|
| `SmallFoundation` | Replaces `import Foundation`: `FoundationEssentials`, geometry and `String(format:)` |
| `UIKit`, `Metal` | A few types that SwiftUI apps touch |
| `RealityKit` | Entities, meshes, materials and lights. `web/scene.ts` draws them with WebGL 2 |
| `AVFoundation` | `AVAudioEngine` with source nodes. `web/audio.ts` plays the samples |
| `ComposableArchitecture` | Reducers, stores, effects, `@Shared`, dependencies and alerts, with the interface of the library of that name |

`Macros/Macros.swift` has the macros, such as `@Reducer`. They are built with the SwiftSyntax that comes with the toolchain.

**Supported so far:** `Text`, `Label`, `Image(systemName:)`, `Button` with styles, `Toggle`, `Slider`, `ProgressView`, `Picker`
as a menu, alerts, shapes, `Color`, `LinearGradient`, `Canvas`, stacks, `Grid`, `GeometryReader`, `Spacer`, `ForEach`, `Group`, `ScrollView`, `Form` with `Section`, `NavigationStack` with `NavigationLink(destination:)` and
inline titles; the common size, layer, style and event modifiers; `@State`, `@Binding`, `@Bindable`, `@Observable`,
`@Environment`, `@GestureState`, `DragGesture`, `withAnimation`, `Task`, and `@AppStorage`, which is kept in memory only. Anything else is a compile error that names what is missing.

**Not yet:** text fields, `List`, sheets, large titles, `NavigationPath`, gestures other than taps and drags, images and fonts
from the app, networking, Combine (the module is empty).

**Differences from iOS:** symbols are our own drawings, because Apple's may not be used on other platforms, and there are only
a few. San Francisco appears only on Apple devices, and its rounded design only in Safari. Menus look alike but were not measured, and iOS 26's glass is only hinted at.
3D light is fitted to pictures from the iOS simulator; its colors are within a few shades.

## Tests

```sh
python3 -m unittest discover tests    # tools, layouts and controls (needs a Mac with Xcode, and Node)
node --test "tests/*.test.mjs"        # opening uploads
npx -p typescript tsc                 # the types in engine/web; a build does not check them
```

`tests/test_layout.py` builds the views in `tests/layout/shared` twice, with Apple's SwiftUI and with ours, and compares the
frame of every view. Add a case there for each layout rule the engine gains.
`tests/test_controls.py` taps and drags in a small app and checks what the screen shows.
