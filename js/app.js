// The page: lists apps, takes uploads, and runs the chosen app in a phone.
import { checkFormat } from "./bundle.js";
import * as library from "./library.js";
import { DEVICES, Phone, turn } from "./phone.js";

const $ = (id) => document.getElementById(id);
const phone = new Phone($("stage"));
let selected = null; // the installed app on the phone
let frame = null;
let latestRequest = 0; // so a slow download can't replace a later choice

// MARK: - Running an app

function run(app) {
  checkFormat(app); // it may have been uploaded long ago
  selected = app;
  const upright = DEVICES.find((d) => d.id === $("device").value);
  const device = app.orientation === "landscape" ? turn(upright) : upright;
  const url = library.runURL(app.key);
  $("full").href = url;
  $("full").hidden = false;
  url.searchParams.set("scheme", $("scheme").value);
  url.searchParams.set("top", device.top);
  url.searchParams.set("bottom", device.bottom);
  url.searchParams.set("side", device.side ?? 0);
  $("empty").hidden = true;
  $("restart").disabled = false;
  $("state").textContent = `Starting ${app.name}…`;
  frame = phone.show(url.href, app.name, device, $("scheme").value);
}

function stop() {
  selected = frame = null;
  phone.clear();
  $("full").hidden = true;
  $("empty").hidden = false;
  $("restart").disabled = true;
  $("state").textContent = "";
}

window.addEventListener("message", ({ source, origin, data }) => {
  if (!frame || source !== frame.contentWindow || origin !== location.origin || data?.source !== "swiftweb") return;
  if (data.type === "ready") frame.contentWindow.focus(); // so that keys reach the app
  $("state").textContent = data.type === "ready" ? `${selected.name} is running${Object.keys(selected.keys ?? {}).length ? ". The arrow keys work too." : ""}` : `${selected.name} stopped`;
});

// MARK: - Choosing an app

/** Runs `work`, which returns an installed app, then starts that app. */
async function open(work) {
  const request = ++latestRequest;
  showError("");
  try {
    const app = await work();
    if (request === latestRequest) run(app);
    await render();
  } catch (error) {
    if (request === latestRequest) $("state").textContent = "";
    showError(error.message);
  }
}

function upload(file) {
  return open(async () => {
    $("state").textContent = `Unpacking ${file.name}…`;
    return library.install(await file.arrayBuffer(), "uploaded");
  });
}

function openPublished(entry) {
  return open(async () => {
    $("state").textContent = `Downloading ${entry.name}…`;
    return library.fetchPublished(entry);
  });
}

async function removeUpload(app) {
  await library.remove(app.key);
  if (selected?.key === app.key) stop();
  await render();
}

function showError(text) {
  $("message").textContent = text;
  $("message").hidden = !text;
}

// MARK: - Lists

function row(app, key, detail, onOpen, onRemove) {
  const item = document.createElement("li");
  item.classList.toggle("selected", selected?.key === key);
  const button = document.createElement("button");
  button.type = "button";
  button.className = "open";
  const small = document.createElement("small");
  small.textContent = detail;
  button.append(app.name, small);
  button.addEventListener("click", onOpen);
  item.append(button);
  if (app.link?.startsWith("https://")) {
    const source = document.createElement("a");
    source.href = app.link;
    source.target = "_blank";
    source.rel = "noopener";
    source.className = "source";
    source.textContent = "Source";
    source.setAttribute("aria-label", `Source of ${app.name}`);
    item.append(source);
  }
  if (onRemove) {
    const remove = document.createElement("button");
    remove.type = "button";
    remove.className = "remove";
    remove.textContent = "Remove";
    remove.setAttribute("aria-label", `Remove ${app.name}`);
    remove.addEventListener("click", onRemove);
    item.append(remove);
  }
  return item;
}

function fill(list, rows, emptyText) {
  if (!rows.length) {
    const item = document.createElement("li");
    item.className = "none";
    item.textContent = emptyText;
    rows = [item];
  }
  list.replaceChildren(...rows);
}

const megabytes = (bytes) => `${(bytes / 1e6).toFixed(1)} MB`;

async function render() {
  const uploads = (await library.installed()).filter((app) => app.origin === "uploaded");
  fill($("published"), publishedApps.map((entry) =>
    row(entry, `published-${entry.id}`, [megabytes(entry.bytes), entry.credit].filter(Boolean).join(" · "), () => openPublished(entry))),
  "No apps published yet.");
  fill($("uploaded"), uploads.map((app) =>
    row(app, app.key, `${megabytes(app.wasmBytes)} unpacked`, () => open(async () => app), () => removeUpload(app))),
  "Nothing uploaded in this browser.");
}

// MARK: - Start

for (const device of DEVICES) $("device").add(new Option(device.name, device.id));
$("scheme").value = matchMedia("(prefers-color-scheme: dark)").matches ? "dark" : "light";
for (const id of ["device", "scheme"]) $(id).addEventListener("change", () => selected && run(selected));
$("restart").addEventListener("click", () => selected && run(selected));
$("file").addEventListener("change", ({ target }) => {
  if (target.files[0]) upload(target.files[0]);
  target.value = ""; // so the same file can be chosen again after a rebuild
});

// A file dropped anywhere on the page is an upload.
for (const type of ["dragover", "dragleave", "drop"]) {
  window.addEventListener(type, (event) => {
    event.preventDefault();
    $("drop").classList.toggle("over", type === "dragover");
    if (type === "drop" && event.dataTransfer.files[0]) upload(event.dataTransfer.files[0]);
  });
}

let publishedApps = [];
if (!("serviceWorker" in navigator)) {
  showError("This browser can't run apps here. Try a current version of Safari, Chrome or Firefox, outside private browsing.");
} else {
  try {
    await navigator.serviceWorker.register("sw.js", { updateViaCache: "none" });
    await navigator.serviceWorker.ready;
    publishedApps = await library.published();
  } catch (error) {
    showError(`The page could not start: ${error.message}`);
  }
  await render();
}
