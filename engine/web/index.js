// The page's side of the engine: it starts the app's WebAssembly and shows the boxes Swift sends.
// Sources/CHost/include/CHost.h lists the functions Swift may call.

import { operatingSystem, supplyMissing } from "./wasi.js";

const decoder = new TextDecoder();
const encoder = new TextEncoder();
const container = document.getElementById("app");
let app; // the WebAssembly instance's exports
let strings = {};
let isScheduled = false;

const read = (at, length) => decoder.decode(new Uint8Array(app.memory.buffer, at, length));

// MARK: - Measuring text

const ruler = document.createElement("div");
ruler.setAttribute("aria-hidden", "true");
ruler.style.cssText = "position:absolute;visibility:hidden;left:0;top:0;width:0;height:0;overflow:hidden";
const line = document.createElement("div");
ruler.append(line);

const TEXT = "white-space:pre-wrap;overflow-wrap:break-word";

/** Puts text in the ruler, broken into lines as iOS does. */
function layOut(text, css, width) {
  line.style.cssText = `${css};width:${width};${TEXT}`;
  line.textContent = text;

  // iOS doesn't leave a word alone on the last line: it moves the word before it down too.
  const words = [...text.matchAll(/\S+/g)].slice(-3);
  if (words.length < 3) return;
  const [first, second, last] = words.map(({ index, 0: word }) => {
    const range = document.createRange();
    range.setStart(line.firstChild, index);
    range.setEnd(line.firstChild, index + word.length);
    return range.getBoundingClientRect();
  });
  const isAlone = last.top > second.top && second.top === first.top;
  const space = second.left - first.right;
  if (!isAlone || second.width + space + last.width > line.clientWidth) return;
  const pair = document.createElement("span");
  pair.style.whiteSpace = "nowrap";
  pair.textContent = text.slice(words[1].index);
  line.replaceChildren(text.slice(0, words[1].index), pair);
}

/** The width of the longest line, and how many lines there are. */
function measure(text, css, maxWidth) {
  const width = Number.isFinite(maxWidth) ? `${Math.max(0, maxWidth)}px` : "max-content";
  layOut(text, css, width);
  const range = document.createRange();
  range.selectNodeContents(line);
  const parts = [...range.getClientRects()];
  if (!parts.length) return [0, 1];
  const lineHeight = parseFloat(line.style.lineHeight);
  const longest = Math.max(...parts.map((part) => part.right)) - Math.min(...parts.map((part) => part.left));
  return [longest, Math.max(1, Math.round(line.getBoundingClientRect().height / lineHeight))];
}

/** San Francisco's ascent, as a share of the font size: where iOS puts the baseline. */
const ASCENT = 0.95215;
const shifts = new Map();

/** How far to move text so that its baseline is where iOS has it. Browsers round it differently. */
function baselineShift(style) {
  const font = `${style.font}`;
  if (!shifts.has(font)) {
    line.style.cssText = `font:${font}`;
    const mark = document.createElement("span");
    mark.style.cssText = "display:inline-block;width:0;height:0";
    line.replaceChildren(mark);
    const baseline = mark.getBoundingClientRect().bottom - line.getBoundingClientRect().top;
    // iOS rounds it to a pixel, and an iPhone has three per point.
    shifts.set(font, Math.round(parseFloat(style.fontSize) * ASCENT * 3) / 3 - baseline);
  }
  return shifts.get(font);
}

// MARK: - Showing boxes

const SVG = "http://www.w3.org/2000/svg";
let shown = new Map(); // id → { element, record, kind }

function show(screen) {
  const next = new Map();
  const elements = [];
  const positions = new Map(); // parent element → how many of its children are placed

  for (const record of screen.split("\x1e")) {
    if (!record) continue;
    const fields = record.split("\x1f");
    const [id, parentIndex, kind] = fields;
    let box = shown.get(id);
    if (box?.kind !== kind) {
      box?.element.remove();
      box = { element: create(kind), kind, record: "" };
    }
    const isNew = !box.record;
    // The parent's index and the action's number can change while the box looks the same.
    if (box.record !== record) update(box.element, kind, fields);
    box.record = record;
    next.set(id, box);
    elements.push(box.element);

    const parent = parentIndex === "-1" ? container : elements[parentIndex];
    const position = positions.get(parent) ?? 0;
    if (parent.children[position] !== box.element) parent.insertBefore(box.element, parent.children[position] ?? null);
    positions.set(parent, position + 1);
    if (isNew && box.element.dataset.page > 0 && !isCalm.matches) box.element.animate({ transform: ["translateX(100%)", "none"] }, MOVE);
  }
  const gone = new Set([...shown].filter(([id, box]) => next.get(id) !== box).map(([, box]) => box.element));
  // Boxes inside a box that goes leave with it, so a page can slide out whole.
  for (const element of gone) if (!gone.has(element.parentElement)) leave(element);
  shown = next;
  for (const { element } of next.values()) if (element.dataset.anchor) placeBeside(element, next.get(element.dataset.anchor)?.element);
}

const MOVE = { duration: 350, easing: "cubic-bezier(.2,.8,.2,1)" };
const isCalm = matchMedia("(prefers-reduced-motion: reduce)");

function leave(element) {
  if (!element.hasAttribute("data-page") || isCalm.matches) return element.remove();
  element.style.pointerEvents = "none";
  element.animate({ transform: ["none", "translateX(100%)"] }, MOVE).finished.finally(() => element.remove());
}

/** Moves a menu to the lower right of its button, within the screen. Swift doesn't know how far lists are scrolled. */
function placeBeside(menu, anchor) {
  if (!anchor) return;
  const screen = container.getBoundingClientRect(), button = anchor.getBoundingClientRect();
  const { offsetWidth: width, offsetHeight: height } = menu, margin = 8;
  const clamp = (value, most) => Math.max(margin, Math.min(value, most - margin));
  menu.style.left = `${clamp(button.right - screen.left - width, screen.width - width)}px`;
  menu.style.top = `${clamp(button.top - screen.top, screen.height - height)}px`;
}

function create(kind) {
  if (kind !== "path") return document.createElement("div");
  const element = document.createElementNS(SVG, "svg");
  element.append(document.createElementNS(SVG, "path"));
  element.setAttribute("aria-hidden", "true");
  return element;
}

function update(element, kind, [, , , x, y, width, height, css, content, action, attributes]) {
  const place = `position:absolute;left:${x}px;top:${y}px;width:${width}px;height:${height}px`;
  if (kind === "path") {
    element.style.cssText = `${place};overflow:visible`;
    element.setAttribute("preserveAspectRatio", "none");
    element.firstChild.setAttribute("d", content);
    element.firstChild.style.cssText = css;
  } else if (kind === "text") {
    // A hair wider than measured, so rounding can't move a word to the next line.
    const roomy = `${Number(width) + 0.05}px`;
    layOut(content, css, roomy);
    element.replaceChildren(...line.childNodes); // before the ruler is used again
    element.style.cssText = `${place};width:${roomy};${TEXT};${css}`;
    // Browsers round `top` to a whole pixel for text, but not a transform.
    element.style.transform = `translateY(${Number(y) + baselineShift(element.style)}px)`;
    element.style.top = 0;
  } else {
    element.style.cssText = `${place};${css}`;
  }

  if (kind !== "path") for (const { name } of [...element.attributes]) if (name !== "style") element.removeAttribute(name);
  for (const attribute of attributes.split("\x1d").filter(Boolean)) {
    const split = attribute.indexOf("=");
    element.setAttribute(attribute.slice(0, split), attribute.slice(split + 1));
  }
  element.dataset.action = action;
  if (action !== "-1") {
    if (!element.hasAttribute("role")) element.setAttribute("role", "button");
    element.tabIndex = 0;
    element.style.cursor = "pointer";
  }
}

function tap(event) {
  const dismiss = event.key === "Escape" && container.querySelector("[data-dismiss]");
  if (dismiss) return app.swiftweb_tap(Number(dismiss.dataset.action));
  const target = event.target.closest?.('[data-action]:not([data-action="-1"])');
  if (!target) return;
  if (event.type === "keydown") {
    if (event.key !== "Enter" && event.key !== " ") return;
    event.preventDefault();
  }
  app.swiftweb_tap(Number(target.dataset.action));
}

// MARK: - The functions Swift calls

const host = {
  measure_text(text, length, css, cssLength, maxWidth, result) {
    const [width, lines] = measure(read(text, length), read(css, cssLength), maxWidth);
    new Float64Array(app.memory.buffer, result, 2).set([width, lines]);
  },
  commit(at, length) { show(read(at, length)); },
  schedule() {
    if (isScheduled) return;
    isScheduled = true;
    requestAnimationFrame(() => { isScheduled = false; app.swiftweb_render(); });
  },
  translate(key, length, buffer, capacity) {
    const value = strings[read(key, length)];
    if (value === undefined) return -1;
    const bytes = encoder.encode(value);
    if (bytes.length <= capacity) new Uint8Array(app.memory.buffer, buffer, bytes.length).set(bytes);
    return bytes.length;
  },
  log(text, length) { console.info(read(text, length)); },
};

// MARK: - Starting

export async function init({ module: response }) {
  const module = await WebAssembly.compileStreaming(response);
  const imports = { swiftweb: host, wasi_snapshot_preview1: supplyMissing(module, operatingSystem(() => app.memory)) };
  app = (await WebAssembly.instantiate(module, imports)).exports;
  strings = await fetch("strings.json").then((file) => (file.ok ? file.json() : {}));

  document.body.append(ruler);
  const style = document.createElement("style");
  style.textContent = "[data-row]:active { filter: brightness(.88); } #app :focus:not(:focus-visible) { outline: none; }";
  document.head.append(style);
  container.addEventListener("click", tap);
  container.addEventListener("keydown", tap);

  app._initialize();
  (app.__main_argc_argv ?? app.main)(0, 0);

  const options = new URLSearchParams(location.search);
  const dark = matchMedia("(prefers-color-scheme: dark)");
  const resize = () => app.swiftweb_resize(container.clientWidth, container.clientHeight,
    Number(options.get("top")) || 0, Number(options.get("bottom")) || 0, dark.matches ? 1 : 0);
  new ResizeObserver(resize).observe(container);
  dark.addEventListener("change", resize);
  resize();
  requestAnimationFrame(() => document.dispatchEvent(new Event("appready")));
}
