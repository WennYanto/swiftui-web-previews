// Runs a compiled app without a page and prints the frame of each labelled box as JSON.
// Usage: node run.mjs app.wasm
import { readFileSync } from "node:fs";
import { operatingSystem, supplyMissing } from "../../engine/web/wasi.js";

const module = new WebAssembly.Module(readFileSync(process.argv[2]));
let app, screen = "";
const read = (at, length) => new TextDecoder().decode(new Uint8Array(app.memory.buffer, at, length));
const swiftweb = {
  commit: (at, length) => { screen = read(at, length); },
  log: (at, length) => console.error(read(at, length)),
  load: () => -1,
  save() {}, schedule() {}, measure_text() { throw new Error("The layouts must not contain text."); },
};
app = new WebAssembly.Instance(module, {
  swiftweb, wasi_snapshot_preview1: supplyMissing(module, operatingSystem(() => app.memory)),
}).exports;
app._initialize();
app.__main_argc_argv(0, 0);
app.swiftweb_resize(400, 800, 0, 0, 0);
app.swiftweb_render();

const origins = [], frames = {};
for (const record of screen.split("\x1e").filter(Boolean)) {
  const [, parent, , x, y, width, height, , , , attributes] = record.split("\x1f");
  const [left, top] = origins[parent] ?? [0, 0];
  const frame = [left + Number(x), top + Number(y), Number(width), Number(height)];
  origins.push(frame);
  const name = /^aria-label=(.*)/.exec(attributes)?.[1];
  if (name) (frames[name] ??= []).push(frame);
}
console.log(JSON.stringify(frames));
