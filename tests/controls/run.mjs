// Operates the controls as a person would, and checks the screen. Usage: node run.mjs app.wasm
import assert from "node:assert/strict";
import { start } from "../run-app.mjs";

const { boxes, tap, drag } = start(process.argv[2]);
const inside = (box, outer) => { for (let b = box; b; b = b.parent) if (b === outer) return true; return false; };
const page = () => boxes().filter((b) => "data-page" in b.attributes).at(-1);
const texts = () => { const all = boxes(), top = all.filter((b) => "data-page" in b.attributes).at(-1); return all.filter((b) => b.text && inside(b, top)).map((b) => b.text); };
const labelled = (name, role) => boxes().filter((b) => b.attributes["aria-label"] === name && (!role || b.attributes.role === role)).at(-1);
/** The innermost box that can be tapped around a text. */
const around = (text) => { let box = boxes().filter((b) => b.text === text).at(-1); while (box && box.action < 0) box = box.parent; return box; };
const items = () => boxes().filter((b) => b.attributes.role === "menuitemradio");

assert.equal(page().attributes["data-page"], "0");
assert.equal(labelled("Off limits", "switch").action, -1, "a disabled switch can't be tapped");

tap(around("Open"));
assert.equal(page().attributes["data-page"], "1");
assert.ok(texts().includes("Things") && texts().includes("Page"));

tap(labelled("Switch", "switch"));
assert.equal(labelled("Switch", "switch").attributes["aria-checked"], "false", "a switch shows its new value at once");

assert.equal(items().length, 0);
tap(around("Fruit"));
assert.deepEqual(items().map((b) => b.attributes["aria-checked"]), ["true", "false", "false"]);
tap(labelled("Close menu"));
assert.equal(items().length, 0);
assert.ok(texts().includes("Apple"), "a tap elsewhere changes nothing");
tap(around("Fruit"));
tap(items()[2]);
assert.equal(items().length, 0);
assert.ok(texts().includes("plum") && !texts().includes("Apple"));

tap(around("Count 0 0"));
assert.ok(texts().includes("Count 1 1"));
tap(around("Leave"));
assert.equal(page().attributes["data-page"], "0", "dismiss goes back");

tap(around("Open"));
assert.ok(texts().includes("Count 1 0"), "@AppStorage outlives a page, and @State doesn't");
assert.equal(labelled("Switch", "switch").attributes["aria-checked"], "false");
tap(labelled("Back"));
assert.equal(page().attributes["data-page"], "0");

// The parts that games use.
const shown = () => boxes().filter((b) => b.text).map((b) => b.text);
tap(around("Play"));
tap(around("Add"));
assert.ok(shown().includes("Counted 1"));
tap(around("Add later"));
assert.ok(shown().includes("Counted 1"), "a task doesn't hold up the app");
await new Promise((done) => setTimeout(done, 200));
assert.ok(shown().includes("Counted 2"), "a task goes on after it slept");

tap(around("Erase all"));
assert.ok(shown().includes("Erase?"));
tap(around("Keep"));
assert.ok(shown().includes("Counted 2") && !shown().includes("Erase?"));
tap(around("Erase all"));
tap(around("Erase"));
assert.ok(shown().includes("Counted 0") && !shown().includes("Erase?"));

const pad = boxes().find((b) => "data-touch" in b.attributes);
const lift = drag(pad, [10, 10], [70, 20]);
assert.ok(shown().includes("Held at 70"));
lift();
assert.ok(shown().includes("Free at 70"), "@GestureState falls back when the finger lifts");
