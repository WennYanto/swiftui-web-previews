// The phone an app is shown in. As on an iPhone, the app fills the whole screen and the status bar and
// home indicator lie on top. The app is told how much room they take: its safe area.

/** Held sideways, the island takes room on the left. iOS keeps the same room free on the right. Sideways apps are mostly
    games, which hide the home indicator. */
export function turn({ width, height, top, bottom, ...device }) {
  return { ...device, width: height, height: width, top: 0, bottom: bottom ? 20 : 0, isHomeHidden: true, side: bottom ? top : 0, isSideways: true };
}

/** Sizes in points, portrait. `top` and `bottom` are the safe areas. */
export const DEVICES = [
  { id: "iphone-17", name: "iPhone 17", width: 402, height: 874, top: 62, bottom: 34, corner: 55 },
  { id: "iphone-17-pro-max", name: "iPhone 17 Pro Max", width: 440, height: 956, top: 62, bottom: 34, corner: 55 },
  { id: "iphone-se", name: "iPhone SE", width: 375, height: 667, top: 20, bottom: 0, corner: 8 },
];

const BEZEL = 24;

export class Phone {
  #stage; #element; #device;

  constructor(stage) {
    this.#stage = stage;
    new ResizeObserver(() => this.#fit()).observe(stage);
  }

  /** Starts `url` in a new phone, replacing the one on the stage. */
  show(url, title, device, scheme) {
    this.#element?.remove();
    this.#device = device;

    const phone = document.createElement("div");
    phone.className = `phone ${scheme}`;
    phone.style.width = `${device.width}px`;
    phone.style.height = `${device.height}px`;
    phone.style.setProperty("--corner", `${device.corner}px`);

    const bar = document.createElement("div");
    bar.className = `status-bar${device.bottom ? "" : " small"}${device.isSideways ? " sideways" : ""}`;
    if (device.isSideways) bar.style.width = `${device.side}px`;
    else bar.style.height = `${device.top}px`;
    bar.setAttribute("aria-hidden", "true");
    bar.innerHTML = `${device.isSideways ? "" : '<span class="time">9:41</span>'}${device.bottom ? '<span class="island"></span>' : ""}`;

    const frame = document.createElement("iframe");
    frame.title = title;
    frame.src = url;
    frame.allow = "autoplay; clipboard-write; fullscreen";
    phone.append(frame, bar);

    if (device.bottom && !device.isHomeHidden) {
      const home = document.createElement("div");
      home.className = "home";
      home.style.height = `${device.bottom}px`;
      phone.append(home);
    }
    this.#element = phone;
    this.#stage.append(phone);
    this.#fit();
    return frame;
  }

  clear() {
    this.#element?.remove();
    this.#element = undefined;
  }

  #fit() {
    if (!this.#element) return;
    const { width, height } = this.#device;
    const scale = Math.min(1, (this.#stage.clientHeight - BEZEL) / (height + BEZEL), (this.#stage.clientWidth - BEZEL) / (width + BEZEL));
    this.#element.style.transform = `translate(-50%, -50%) scale(${scale})`;
  }
}
