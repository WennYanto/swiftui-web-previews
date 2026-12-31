// Opens a `.swiftweb` file and checks that it is something the player can run.
import { readZip } from "./zip.js";

const FORMAT = 2; // also in tools/bundle.py

const TYPES = {
  js: "text/javascript", mjs: "text/javascript", wasm: "application/wasm", json: "application/json",
  png: "image/png", jpg: "image/jpeg", jpeg: "image/jpeg", gif: "image/gif", svg: "image/svg+xml",
  pdf: "application/pdf", ttf: "font/ttf", otf: "font/otf", txt: "text/plain", strings: "text/plain",
};

export function contentType(name) {
  return TYPES[name.split(".").pop().toLowerCase()] ?? "application/octet-stream";
}

/** Throws when an app was built for another version of the player. */
export function checkFormat(info) {
  if (info.format !== FORMAT) throw new Error("This app was made by a different version of the tool. Build it again.");
}

/** Returns `{ info, entries }`, or throws an Error whose message can be shown to the user. */
export async function openBundle(buffer) {
  const entries = readZip(buffer);
  const names = new Set(entries.map((entry) => entry.name));

  if ([...names].some((name) => name.startsWith("Payload/") || name.includes(".app/"))) {
    throw new Error("This is an iPhone app (.ipa or .app), which only runs on Apple devices. "
      + "Build it with ./preview.py build and upload the .swiftweb file instead.");
  }
  if (!names.has("bundle.json")) {
    throw new Error("This isn't a .swiftweb file. Build one with ./preview.py build.");
  }

  const text = new TextDecoder().decode(await entries.find((entry) => entry.name === "bundle.json").bytes());
  const info = JSON.parse(text);
  checkFormat(info);
  if (!/^[a-z0-9][a-z0-9-]*$/.test(info.id ?? "")) throw new Error("The app's id is missing or invalid.");
  if (typeof info.name !== "string" || typeof info.version !== "string") throw new Error("The app's details are incomplete.");
  if (!names.has("index.js") || !names.has(info.wasm)) throw new Error("The app's code is missing from the file.");
  return { info, entries };
}
