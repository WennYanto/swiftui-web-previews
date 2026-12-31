// Tests for opening uploads. Run: node --test "tests/*.test.mjs"
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import test from "node:test";
import { contentType, openBundle } from "../site/js/bundle.js";
import { isSafePath, readZip } from "../site/js/zip.js";

const INFO = { format: 1, id: "demo", name: "Demo", version: "abc", wasm: "Demo.wasm", wasmBytes: 5 };
const GOOD = { "bundle.json": JSON.stringify(INFO), "index.js": "export {}", "Demo.wasm": "x".repeat(5000) };

/** Makes a zip with Python's writer, the one preview.py uses. */
function zip(files, method = "ZIP_DEFLATED") {
  const folder = mkdtempSync(join(tmpdir(), "swiftweb-"));
  try {
    const path = join(folder, "a.zip");
    execFileSync("python3", ["-I", "-c", `import json,sys,zipfile
with zipfile.ZipFile(sys.argv[1], "w", zipfile.${method}) as z:
    for name, text in json.loads(sys.argv[2]).items(): z.writestr(name, text)`, path, JSON.stringify(files)]);
    const bytes = readFileSync(path);
    return bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
  } finally {
    rmSync(folder, { recursive: true });
  }
}

test("reads compressed and stored files", async () => {
  for (const method of ["ZIP_DEFLATED", "ZIP_STORED"]) {
    const { info, entries } = await openBundle(zip(GOOD, method));
    assert.deepEqual(info, INFO);
    const wasm = await entries.find((e) => e.name === "Demo.wasm").bytes();
    assert.equal(new TextDecoder().decode(wasm), GOOD["Demo.wasm"]);
  }
});

test("explains why an iPhone app can't be used", async () => {
  await assert.rejects(openBundle(zip({ "Payload/Demo.app/Demo": "arm64" })), /only runs on Apple devices/);
});

test("refuses files that aren't bundles", async () => {
  await assert.rejects(openBundle(new TextEncoder().encode("just some text, longer than a zip's end record").buffer), /isn't a zip/);
  await assert.rejects(openBundle(new ArrayBuffer(3)), /isn't a zip/);
  await assert.rejects(openBundle(zip({ "readme.txt": "hi" })), /isn't a \.swiftweb/);
  const { "Demo.wasm": _, ...withoutCode } = GOOD;
  await assert.rejects(openBundle(zip(withoutCode)), /code is missing/);
});

test("refuses bad details", async () => {
  const withInfo = (change) => zip({ ...GOOD, "bundle.json": JSON.stringify({ ...INFO, ...change }) });
  await assert.rejects(openBundle(withInfo({ format: 2 })), /different version/);
  await assert.rejects(openBundle(withInfo({ id: "../other" })), /id is missing or invalid/);
});

test("refuses paths that leave the app's folder", () => {
  for (const name of ["../a", "/a", "a/../b", "a\\b", "a//b", "a?b", "%2e%2e/a", ""]) assert.equal(isSafePath(name), false, name);
  assert.equal(isSafePath("assets/Fonts/Bungee Layers.otf"), true);
  assert.throws(() => readZip(zip({ "../evil.js": "x" })), /Unsafe file name/);
});

test("names content types the browser insists on", () => {
  assert.equal(contentType("Demo.wasm"), "application/wasm");
  assert.equal(contentType("a/index.js"), "text/javascript");
  assert.equal(contentType("unknown.bin"), "application/octet-stream");
});
