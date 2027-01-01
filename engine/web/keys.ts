// Lets a keyboard hold and turn things, because a mouse is only one finger. An app's settings say which key does what:
//   "ArrowUp": { "press": "Gas" }                          holds the view with this accessibility label
//   "ArrowLeft": { "turn": "Steering wheel", "degrees": -100 }   drags the view around its middle
import type { KeySettings } from "./swift.d.ts";

/** A finger that a key puts on a view. It turns toward `goal`. */
interface Finger {
  id: number;
  element: HTMLElement;
  box: { left: number; top: number; width: number; height: number };
  isTurn: boolean;
  degrees: number;
  goal: number;
}

const DEGREES_PER_SECOND = 260;

export function listenToKeys(keys: KeySettings, container: HTMLElement) {
  const fingers = new Map<string, Finger>(); // label → the finger on that view
  const held = new Set<string>();
  let count = 1000; // far from the numbers that browsers give real fingers

  const find = (label: string) => [...container.querySelectorAll<HTMLElement>("[aria-label]")].filter((e) => e.getAttribute("aria-label") === label)
    .map((e) => e.closest<HTMLElement>("[data-touch]") ?? e.querySelector<HTMLElement>("[data-touch]")).find(Boolean);

  function send(type: string, finger: Finger) {
    const box = finger.box, turn = ((finger.degrees - 90) * Math.PI) / 180, reach = finger.isTurn ? box.width * 0.4 : 0;
    finger.element.dispatchEvent(new PointerEvent(type, {
      bubbles: true, pointerId: finger.id, button: 0,
      clientX: box.left + box.width / 2 + Math.cos(turn) * reach, clientY: box.top + box.height / 2 + Math.sin(turn) * reach,
    }));
  }

  function change() {
    const wanted = new Map<string, { isTurn: boolean; degrees: number }>();
    for (const key of held) {
      const { press, turn, degrees = 0 } = keys[key];
      wanted.set((press ?? turn)!, { isTurn: Boolean(turn), degrees: (wanted.get(turn!)?.degrees ?? 0) + degrees });
    }
    for (const [label, finger] of fingers) if (!wanted.has(label)) { send("pointerup", finger); fingers.delete(label); }
    for (const [label, { isTurn, degrees }] of wanted) {
      const finger = fingers.get(label);
      if (finger) { finger.goal = degrees; continue; }
      const element = find(label);
      if (!element) continue;
      const outer = element.offsetParent!.getBoundingClientRect(); // doesn't turn or shrink with the view
      const box = { left: outer.left + element.offsetLeft, top: outer.top + element.offsetTop, width: element.offsetWidth, height: element.offsetHeight };
      const added = { id: count++, element, box, isTurn, degrees: 0, goal: degrees };
      fingers.set(label, added);
      send("pointerdown", added);
    }
    if (!isMoving && [...fingers.values()].some((f) => f.isTurn)) { isMoving = true; last = performance.now(); requestAnimationFrame(move); }
  }

  let isMoving = false, last = 0;
  function move(time: number) {
    const step = (Math.max(0, time - last) / 1000) * DEGREES_PER_SECOND;
    last = time;
    const turning = [...fingers.values()].filter((f) => f.isTurn);
    for (const finger of turning) {
      const next = finger.degrees + Math.max(-step, Math.min(step, finger.goal - finger.degrees));
      if (next !== finger.degrees) { finger.degrees = next; send("pointermove", finger); }
    }
    isMoving = turning.length > 0;
    if (isMoving) requestAnimationFrame(move);
  }

  addEventListener("keydown", (event) => {
    if (!keys[event.key] || event.metaKey || event.ctrlKey || event.altKey) return;
    event.preventDefault();
    if (!event.repeat) { held.add(event.key); change(); }
  });
  addEventListener("keyup", (event) => { if (held.delete(event.key)) change(); });
  addEventListener("blur", () => { held.clear(); change(); });
}
