// Prints the frame of each labelled box as JSON. Usage: node run.mjs app.wasm
import { start } from "../run-app.mjs";

const frames = {};
for (const { frame, attributes } of start(process.argv[2]).boxes()) {
  const name = attributes["aria-label"];
  if (name) (frames[name] ??= []).push(frame);
}
console.log(JSON.stringify(frames));
