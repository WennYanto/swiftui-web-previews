// The page's side of the engine: it starts the app's WebAssembly and shows the boxes Swift sends.
// Sources/CHost/include/CHost.h lists the functions Swift may call.

import { audioFunctions } from "./audio.ts";
import { listenToKeys } from "./keys.ts";
import { sceneFunctions } from "./scene.ts";
import type { BoxFields, KeySettings, Kind, SwiftApp } from "./swift.d.ts";
import { operatingSystem, supplyMissing } from "./wasi.ts";

const decoder = new TextDecoder();
const encoder = new TextEncoder();
const container = document.getElementById("app")!;
let app: SwiftApp; // the WebAssembly instance's exports
let strings: Record<string, string> = {};
let isScheduled = false;
let seconds = 0; // how long the next screen may take to move into place

const read = (at: number, length: number) => decoder.decode(new Uint8Array(app.memory.buffer, at, length));

// MARK: - Measuring text

const ruler = document.createElement("div");
ruler.setAttribute("aria-hidden", "true");
ruler.style.cssText = "position:absolute;visibility:hidden;left:0;top:0;width:0;height:0;overflow:hidden";
const line = document.createElement("div");
ruler.append(line);

const TEXT = "white-space:pre-wrap;overflow-wrap:break-word";

/** Where English words may break: "re|sume", "pic|ture". A rough rule, because browsers don't hyphenate words with a capital. */
const SYLLABLE = /(?<=\w[aeiouy])(?=[^\Waeiouy][aeiouy]\w)|(?<=[aeiouy][^\Waeiouy])(?=[^\Waeiouy]\w{2})/gi;

/** iOS hyphenates a word only when it is wider than a whole line. */
function hyphenate(text: string) {
  const range = document.createRange(), whole = line.firstChild;
  if (!whole || line.getBoundingClientRect().height < 1.5 * parseFloat(line.style.lineHeight)) return;
  for (const { index, 0: word } of text.matchAll(/\S+/g)) {
    range.setStart(whole, index);
    range.setEnd(whole, index + word.length);
    if (new Set([...range.getClientRects()].map(({ top }) => top)).size < 2) continue;
    const span = document.createElement("span");
    span.style.hyphens = "manual";
    span.textContent = word.replace(SYLLABLE, "\u00AD");
    line.replaceChildren(text.slice(0, index), span, text.slice(index + word.length));
    return;
  }
}

/** Puts text in the ruler, broken into lines as iOS does. */
function layOut(text: string, css: string, width: string) {
  line.style.cssText = `${css};width:${width};${TEXT}`;
  line.textContent = text;
  hyphenate(text);

  // iOS doesn't leave a word alone on the last line, unless the first line would then have only one: it moves the word
  // before it down too.
  const all = [...text.matchAll(/\S+/g)], words = all.slice(-3);
  if (all.length < 4 || line.childElementCount) return;
  const [first, second, last] = words.map(({ index, 0: word }) => {
    const range = document.createRange();
    range.setStart(line.firstChild!, index);
    range.setEnd(line.firstChild!, index + word.length);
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
function measure(text: string, css: string, maxWidth: number): [width: number, lines: number] {
  const width = Number.isFinite(maxWidth) ? `${Math.max(0, maxWidth)}px` : "max-content";
  layOut(text, css, width);
  const range = document.createRange();
  range.selectNodeContents(line);
  const parts = [...range.getClientRects()];
  if (!parts.length) return [0, 1];
  const lineHeight = parseFloat(line.style.lineHeight);
  const hyphen = line.childElementCount && (line.children[0] as HTMLElement).style.hyphens === "manual" ? 0.46 * parseFloat(line.style.fontSize) : 0; // not in `parts`
  const longest = Math.max(...parts.map((part, index) => part.right + (index < parts.length - 1 ? hyphen : 0))) - Math.min(...parts.map((part) => part.left));
  return [longest, Math.max(1, Math.round(line.getBoundingClientRect().height / lineHeight))];
}

/** San Francisco's ascent, as a share of the font size: where iOS puts the baseline. */
const ASCENT = 0.95215;
const shifts = new Map<string, number>();

/** How far to move text so that its baseline is where iOS has it. Browsers round it differently. */
function baselineShift(style: CSSStyleDeclaration): number {
  // Not `style.font`, which is empty when the digits are monospaced.
  const font = `${style.fontStyle} ${style.fontWeight} ${style.fontSize}/${style.lineHeight} ${style.fontFamily}`;
  if (!shifts.has(font)) {
    line.style.cssText = `font:${font}`;
    const mark = document.createElement("span");
    mark.style.cssText = "display:inline-block;width:0;height:0";
    line.replaceChildren(mark);
    const baseline = mark.getBoundingClientRect().bottom - line.getBoundingClientRect().top;
    // iOS rounds it to a pixel, and an iPhone has three per point.
    shifts.set(font, Math.round(parseFloat(style.fontSize) * ASCENT * 3) / 3 - baseline);
  }
  return shifts.get(font)!;
}

// MARK: - Showing boxes

const FIELD_COUNT: BoxFields["length"] = 11;
const SVG = "http://www.w3.org/2000/svg";
interface Box { element: HTMLElement | SVGElement; record: string; kind: Kind }
let shown = new Map<string, Box>(); // by id

function show(screen: string) {
  const next = new Map<string, Box>();
  const elements: Element[] = [];
  const positions = new Map<Element, number>(); // parent element → how many of its children are placed

  for (const record of screen.split("\x1e")) {
    if (!record) continue;
    const fields = record.split("\x1f") as BoxFields;
    if (fields.length !== FIELD_COUNT) throw new Error(`Swift sent a box with ${fields.length} fields instead of ${FIELD_COUNT}.`);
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

    const parent = parentIndex === "-1" ? container : elements[Number(parentIndex)];
    const position = positions.get(parent) ?? 0;
    if (parent.children[position] !== box.element) parent.insertBefore(box.element, parent.children[position] ?? null);
    positions.set(parent, position + 1);
    if (isNew && Number(box.element.dataset.page) > 0 && !isCalm.matches) box.element.animate({ transform: ["translateX(100%)", "none"] }, MOVE);
  }
  const gone = new Set([...shown].filter(([id, box]) => next.get(id) !== box).map(([, box]) => box.element));
  // Boxes inside a box that goes leave with it, so a page can slide out whole.
  for (const element of gone) if (!gone.has(element.parentElement!)) leave(element);
  shown = next;
  seconds = 0;
  for (const { element } of next.values()) if (element.dataset.anchor) placeBeside(element, next.get(element.dataset.anchor)?.element);
}

const MOVE = { duration: 350, easing: "cubic-bezier(.2,.8,.2,1)" };
const isCalm = matchMedia("(prefers-reduced-motion: reduce)");

function leave(element: HTMLElement | SVGElement) {
  if (!element.hasAttribute("data-page") || isCalm.matches) return element.remove();
  element.style.pointerEvents = "none";
  element.animate({ transform: ["none", "translateX(100%)"] }, MOVE).finished.finally(() => element.remove());
}

/** Moves a menu to the lower right of its button, within the screen. Swift doesn't know how far lists are scrolled. */
function placeBeside(menu: HTMLElement | SVGElement, anchor: Element | undefined) {
  if (!anchor) return;
  const screen = container.getBoundingClientRect(), button = anchor.getBoundingClientRect();
  const { offsetWidth: width, offsetHeight: height } = menu as HTMLElement, margin = 8;
  const clamp = (value: number, most: number) => Math.max(margin, Math.min(value, most - margin));
  menu.style.left = `${clamp(button.right - screen.left - width, screen.width - width)}px`;
  menu.style.top = `${clamp(button.top - screen.top, screen.height - height)}px`;
}

function create(kind: Kind): HTMLElement | SVGElement {
  if (kind !== "path") return document.createElement("div");
  const element = document.createElementNS(SVG, "svg");
  element.append(document.createElementNS(SVG, "path"));
  element.setAttribute("aria-hidden", "true");
  return element;
}

function update(element: HTMLElement | SVGElement, kind: Kind, [, , , x, y, width, height, css, content, action, attributes]: BoxFields) {
  const place = `position:absolute;left:${x}px;top:${y}px;width:${width}px;height:${height}px`;
  if (kind === "path") {
    element.style.cssText = `${place};overflow:visible`;
    element.setAttribute("preserveAspectRatio", "none");
    (element.firstChild as SVGPathElement).setAttribute("d", content);
    (element.firstChild as SVGPathElement).style.cssText = css;
  } else if (kind === "text") {
    // A hair wider than measured, so rounding can't move a word to the next line.
    const roomy = `${Number(width) + 0.05}px`;
    layOut(content, css, roomy);
    element.replaceChildren(...line.childNodes); // before the ruler is used again
    element.style.cssText = `${place};width:${roomy};${TEXT};${css}`;
    // Browsers round `top` to a whole pixel for text, but not a transform.
    element.style.transform = `translateY(${Number(y) + baselineShift(element.style)}px)`;
    element.style.top = "0";
  } else {
    element.style.cssText = `${place};${css}`;
  }
  if (seconds > 0 && !isCalm.matches) element.style.transition = `all ${seconds}s ${MOVE.easing}`;

  if (kind !== "path") for (const { name } of [...element.attributes]) if (name !== "style") element.removeAttribute(name);
  for (const attribute of attributes.split("\x1d").filter(Boolean)) {
    const split = attribute.indexOf("=");
    element.setAttribute(attribute.slice(0, split), attribute.slice(split + 1));
  }
  if (element.dataset.scene) showScene(element as HTMLElement);
  if (element.dataset.touch) element.style.touchAction = "none";
  element.dataset.action = action;
  if (action !== "-1") {
    if (!element.hasAttribute("role")) element.setAttribute("role", "button");
    element.tabIndex = 0;
    element.style.cursor = "pointer";
  }
}

// MARK: - Touches

const PHASE = { pointerdown: 0, pointermove: 1, pointerup: 2, pointercancel: 3 };
const fingers = new Map<number, HTMLElement>(); // pointer → the element it went down on

/** Tells Swift where a finger is on the view it started on, also when it has left that view. */
function touch(event: PointerEvent) {
  if (event.type === "pointerdown") {
    const target = event.button === 0 && (event.target as Element).closest?.<HTMLElement>("[data-touch]");
    if (!target) return;
    fingers.set(event.pointerId, target);
    if (event.isTrusted) target.setPointerCapture(event.pointerId);
  }
  const target = fingers.get(event.pointerId);
  if (!target) return;
  if (event.type === "pointerup" || event.type === "pointercancel") fingers.delete(event.pointerId);
  // The box around it doesn't turn or shrink with the view, so places stay the same while that happens.
  const outer = target.offsetParent?.getBoundingClientRect() ?? { left: 0, top: 0 };
  app.swiftweb_touch(Number(target.dataset.touch), PHASE[event.type as keyof typeof PHASE],
    event.clientX - outer.left - target.offsetLeft, event.clientY - outer.top - target.offsetTop);
}

// MARK: - 3D scenes

let lastFrame = 0;
let isDrawing = false;

function showScene(element: HTMLElement) {
  if (!element.querySelector("canvas")) {
    const canvas = document.createElement("canvas");
    canvas.style.cssText = "position:absolute;width:100%;height:100%;display:block";
    element.append(canvas);
  }
  if (!isDrawing) requestAnimationFrame(drawFrame);
  isDrawing = true;
}

function drawFrame(time: number) {
  isDrawing = Boolean(container.querySelector("[data-scene]"));
  if (!isDrawing) return void (lastFrame = 0);
  app.swiftweb_frame(lastFrame ? (time - lastFrame) / 1000 : 0);
  lastFrame = time;
  requestAnimationFrame(drawFrame);
}

function tap(event: MouseEvent | KeyboardEvent) {
  const dismiss = (event as KeyboardEvent).key === "Escape" && container.querySelector<HTMLElement>("[data-dismiss]");
  if (dismiss) return app.swiftweb_tap(Number(dismiss.dataset.action));
  const target = (event.target as Element).closest?.<HTMLElement>('[data-action]:not([data-action="-1"])');
  if (!target) return;
  if (event.type === "keydown") {
    if ((event as KeyboardEvent).key !== "Enter" && (event as KeyboardEvent).key !== " ") return;
    event.preventDefault();
  }
  app.swiftweb_tap(Number(target.dataset.action));
}

// MARK: - The functions Swift calls

const soon = new MessageChannel();
soon.port1.onmessage = () => app.swiftweb_run_tasks();

const host = {
  measure_text(text: number, length: number, css: number, cssLength: number, maxWidth: number, result: number) {
    const [width, lines] = measure(read(text, length), read(css, cssLength), maxWidth);
    new Float64Array(app.memory.buffer, result, 2).set([width, lines]);
  },
  commit(at: number, length: number) { show(read(at, length)); },
  schedule() {
    if (isScheduled) return;
    isScheduled = true;
    requestAnimationFrame(() => { isScheduled = false; app.swiftweb_render(); });
  },
  animate(time: number) { seconds = time; },
  wake(milliseconds: number) {
    if (milliseconds > 0) setTimeout(() => app.swiftweb_run_tasks(), milliseconds);
    else soon.port2.postMessage(0); // `setTimeout` would wait at least 4 ms
  },
  ...sceneFunctions(() => app.memory, (id) => container.querySelector<HTMLCanvasElement>(`[data-scene="${id}"] canvas`)),
  ...audioFunctions(() => app),
  translate(key: number, length: number, buffer: number, capacity: number) {
    const value = strings[read(key, length)];
    if (value === undefined) return -1;
    const bytes = encoder.encode(value);
    if (bytes.length <= capacity) new Uint8Array(app.memory.buffer, buffer, bytes.length).set(bytes);
    return bytes.length;
  },
  log(text: number, length: number) { console.info(read(text, length)); },
};

// MARK: - Starting

export async function init({ module: response, keys = {} }: { module: Response | PromiseLike<Response>; keys?: KeySettings }) {
  const module = await WebAssembly.compileStreaming(response);
  const imports = { swiftweb: host, wasi_snapshot_preview1: supplyMissing(module, operatingSystem(() => app.memory)) };
  app = (await WebAssembly.instantiate(module, imports)).exports as unknown as SwiftApp;
  strings = await fetch("strings.json").then((file) => (file.ok ? file.json() : {}));

  document.body.append(ruler);
  const style = document.createElement("style");
  style.textContent = "@keyframes turn { to { transform: rotate(1turn); } } [data-spinner] { animation: turn .9s linear infinite; }"
    + " [data-row]:active { filter: brightness(.88); } #app { user-select: none; -webkit-user-select: none; } #app :focus:not(:focus-visible) { outline: none; }";
  document.head.append(style);
  container.addEventListener("click", tap);
  container.addEventListener("keydown", tap);
  listenToKeys(keys, container);
  for (const type of Object.keys(PHASE) as (keyof typeof PHASE)[]) container.addEventListener(type, touch);
  document.addEventListener("visibilitychange", () => app.swiftweb_active(document.hidden ? 0 : 1));

  app._initialize();
  (app.__main_argc_argv ?? app.main!)(0, 0);

  const options = new URLSearchParams(location.search);
  const dark = matchMedia("(prefers-color-scheme: dark)");
  const resize = () => app.swiftweb_resize(container.clientWidth, container.clientHeight,
    Number(options.get("top")) || 0, Number(options.get("bottom")) || 0, Number(options.get("side")) || 0, dark.matches ? 1 : 0);
  new ResizeObserver(resize).observe(container);
  dark.addEventListener("change", resize);
  resize();
  requestAnimationFrame(() => document.dispatchEvent(new Event("appready")));
}
