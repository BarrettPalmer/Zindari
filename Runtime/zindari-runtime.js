// Zindari's internal browser runtime. Applications never import or edit these files.
import { CrashReporter } from "./crash-reporter.js";
import { DOMHost, EventKind } from "./dom-host.js";
import { Hydration } from "./hydration.js";
import { connectNavigation } from "./navigation.js";
import { Requests } from "./requests.js";
import { makeWASI } from "./wasi.js";

// The function that receives the address frees the memory.
function copyText(exports, text) {
  return copyBytes(exports, new TextEncoder().encode(text));
}

function copyBytes(exports, bytes) {
  const address = exports.zindari_allocate(bytes.length);
  if (address === 0) throw new Error("out of memory");
  new Uint8Array(exports.memory.buffer, address, bytes.length).set(bytes);
  return [address, bytes.length];
}

// The data that the server sent with the page, as JSON.
function readData() {
  return new TextEncoder().encode(document.querySelector("#zindari-data")?.textContent ?? "");
}

async function load(url, root, reporter) {
  const response = await fetch(url);
  if (!response.ok) throw new Error(`${url} returned status ${response.status}`);
  const module = await WebAssembly.compileStreaming(response);
  let exports;
  const host = new DOMHost(root, {
    press: (id) => reporter.guard("while handling a press", () => exports.zindari_dispatch(id, EventKind.press)),
    input: (id, text) => reporter.guard("while handling input", () => exports.zindari_input(id, ...copyText(exports, text))),
  });
  const requests = new Requests((id, status, bytes) => reporter.guard("while handling a response", () =>
    exports.zindari_respond(id, status, ...copyBytes(exports, bytes))));
  const bytesAt = (address, length) => new Uint8Array(exports.memory.buffer, address, length);
  const textAt = (address, length) => new TextDecoder().decode(bytesAt(address, length));
  const data = readData();
  const instance = await WebAssembly.instantiate(module, {
    zindari: {
      commit: (address, length) => host.apply(exports.memory.buffer, address, length),
      report: (address, length) => reporter.note(textAt(address, length)),
      request: (id, head, headLength, content, contentLength) => {
        requests.start(id, textAt(head, headLength), bytesAt(content, contentLength).slice());
      },
      cancel: (id) => requests.cancel(id),
      data_size: () => data.length,
      copy_data: (address) => bytesAt(address, data.length).set(data),
    },
    wasi_snapshot_preview1: makeWASI(module, () => exports.memory, (text) => reporter.noteOutput(text)),
  });
  exports = instance.exports;
  return { host, exports };
}

// Collects presses that come before the application can answer them. Links work without it. The returned function ends
// this and returns the buttons.
function rememberPresses(root) {
  const buttons = [];
  const remember = (event) => {
    const button = event.target.closest("button");
    if (button) buttons.push(button);
  };
  root.addEventListener("click", remember);
  return () => {
    root.removeEventListener("click", remember);
    return buttons;
  };
}

export async function start(url, root) {
  const reporter = new CrashReporter(root);
  const early = rememberPresses(root);
  let application;
  let hydration;
  try {
    application = await load(url, root, reporter);
    // The page is empty unless a server rendered it.
    if (root.firstElementChild) hydration = new Hydration(root);
  } catch (error) {
    reporter.report("while loading", error);
    return undefined;
  }
  const { host, exports } = application;
  const begin = performance.now();
  host.hydration = hydration;
  reporter.guard("while starting", () => {
    exports._initialize?.();
    exports.zindari_navigate(...copyText(exports, location.pathname));
    exports.__main_argc_argv(0, 0);
    hydration?.finish();
  });
  host.hydration = undefined;
  const mountMilliseconds = performance.now() - begin;
  connectNavigation(root, (path) =>
    reporter.guard("while showing a page", () => exports.zindari_navigate(...copyText(exports, path)) === 1));
  for (const field of hydration?.typed ?? []) host.replay("input", field);
  for (const button of early()) host.replay("click", button);
  const resources = () => ({ ...host.resources, memoryBytes: exports.memory.buffer.byteLength });
  return { stats: host.stats, resources, mountMilliseconds, hydration: hydration?.report };
}

const root = document.querySelector("[data-zindari-app]");
if (root) globalThis.zindari = await start(root.dataset.zindariApp, root);
