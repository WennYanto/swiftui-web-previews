// Runs a compiled app without a page, for the tests. Every character is 10 points wide and nothing wraps.
import { readFileSync } from "node:fs";
import { operatingSystem, supplyMissing } from "../engine/web/wasi.js";

export function start(file) {
  const module = new WebAssembly.Module(readFileSync(file));
  let app, screen = "";
  const read = (at, length) => new TextDecoder().decode(new Uint8Array(app.memory.buffer, at, length));
  const swiftweb = {
    commit: (at, length) => { screen = read(at, length); },
    log: (at, length) => console.error(read(at, length)),
    translate: () => -1,
    schedule() {},
    animate() {},
    wake: (milliseconds) => { setTimeout(() => { app.swiftweb_run_tasks(); app.swiftweb_render(); }, milliseconds); },
    measure_text(text, length, _css, _cssLength, _maxWidth, result) {
      new Float64Array(app.memory.buffer, result, 2).set([read(text, length).length * 10, 1]);
    },
  };
  // Without a page there are no 3D scenes and no sound.
  for (const { module: from, name } of WebAssembly.Module.imports(module)) if (from === "swiftweb") swiftweb[name] ??= () => {};
  app = new WebAssembly.Instance(module, {
    swiftweb, wasi_snapshot_preview1: supplyMissing(module, operatingSystem(() => app.memory)),
  }).exports;
  app._initialize();
  app.__main_argc_argv(0, 0);
  app.swiftweb_resize(400, 800, 0, 0, 0, 0);
  app.swiftweb_render();

  /** The boxes on the screen, back to front, with frames relative to the screen. */
  const boxes = () => {
    const all = [];
    for (const record of screen.split("\x1e").filter(Boolean)) {
      const [id, parent, kind, x, y, width, height, css, content, action, attributes] = record.split("\x1f");
      const outer = all[parent];
      all.push({
        id, kind, css, action: Number(action), parent: outer, text: kind === "text" ? content : "",
        frame: [(outer?.frame[0] ?? 0) + Number(x), (outer?.frame[1] ?? 0) + Number(y), Number(width), Number(height)],
        attributes: Object.fromEntries(attributes.split("\x1d").filter(Boolean).map((a) => [a.slice(0, a.indexOf("=")), a.slice(a.indexOf("=") + 1)])),
      });
    }
    return all;
  };
  const tap = (box) => { app.swiftweb_tap(box.action); app.swiftweb_render(); };
  /** A finger that goes down on a box, moves through these places in it, and lifts at the last one. */
  const drag = (box, ...places) => {
    const send = (phase, [x, y]) => { app.swiftweb_touch(Number(box.attributes["data-touch"]), phase, x, y); app.swiftweb_render(); };
    places.forEach((place, index) => send(index ? 1 : 0, place));
    return () => send(2, places.at(-1));
  };
  return { boxes, tap, drag };
}
