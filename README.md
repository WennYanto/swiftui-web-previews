# SwiftUI Previews

Runs SwiftUI iOS apps in the browser. Apps are compiled on a Mac, and a static page loads and runs them.

```
 iOS project ──▶ preview.py ──▶ calculator-ui.swiftweb ──▶ the page ──▶ app in a phone frame
 (Swift source)  Swift compiler  WebAssembly + images       unpacks it in the browser
                 + SwiftUIWeb
```

The page can't run an `.ipa` or `.app`: those hold code for Apple's processors and frameworks. It needs the
`.swiftweb` file that `preview.py` builds from source.

## Use

```sh
./setup.sh                          # once: Swift toolchain, WebAssembly SDK, SwiftUIWeb
./preview.py build calculator-ui    # writes dist/calculator-ui.swiftweb
./preview.py serve                  # http://localhost:8080, then upload the file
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
| `preview.py` | The commands |
| `tools/stage.py` | Copies an app's source into a Swift package; never changes the original |
| `tools/bundle.py` | Packs the build into a `.swiftweb` file |
| `compat/` | Our stand-ins for small Apple APIs that SwiftUIWeb lacks, tested against Apple's |
| `site/` | The page, served as it is; no build step |
| `site/js/library.js`, `site/sw.js` | Store unpacked apps in the browser, and serve them to the app's frame |
| `site/runner.html` | Starts one app |
| `swiftuiweb.pin` | The SwiftUIWeb commit used |

## How close to iOS is it?

Apple's SwiftUI doesn't run in browsers. [SwiftUIWeb](https://github.com/iamcgn/swiftui-web) is an independent
implementation of its API, checked by its authors against an iPhone simulator. Known differences:

- SF Symbols are drawn with similar Lucide icons, and the San Francisco font appears only on devices that have it.
- The phone frame draws the status bar and home indicator, so an app can't draw behind them.
- Not every API or framework exists. A build names the imports it can't satisfy.

## Tests

```sh
python3 -m unittest discover tests
node --test "tests/*.test.mjs"
```
