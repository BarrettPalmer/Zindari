// Zindari's internal browser runtime. Applications never import or edit these files.
import { CrashReporter } from "./crash-reporter.js";
import { DOMHost, EventKind } from "./dom-host.js";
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
  const instance = await WebAssembly.instantiate(module, {
    zindari: {
      commit: (address, length) => host.apply(exports.memory.buffer, address, length),
      report: (address, length) => reporter.note(textAt(address, length)),
      request: (id, head, headLength, content, contentLength) => {
        requests.start(id, textAt(head, headLength), bytesAt(content, contentLength).slice());
      },
      cancel: (id) => requests.cancel(id),
    },
    wasi_snapshot_preview1: makeWASI(module, () => exports.memory, (text) => reporter.noteOutput(text)),
  });
  exports = instance.exports;
  return { host, exports };
}

export async function start(url, root) {
  const reporter = new CrashReporter(root);
  let application;
  try {
    application = await load(url, root, reporter);
  } catch (error) {
    reporter.report("while loading", error);
    return undefined;
  }
  const { host, exports } = application;
  const begin = performance.now();
  reporter.guard("while starting", () => {
    exports._initialize?.();
    exports.zindari_navigate(...copyText(exports, location.pathname));
    exports.__main_argc_argv(0, 0);
  });
  connectNavigation(root, (path) =>
    reporter.guard("while showing a page", () => exports.zindari_navigate(...copyText(exports, path)) === 1));
  const resources = () => ({ ...host.resources, memoryBytes: exports.memory.buffer.byteLength });
  return { stats: host.stats, resources, mountMilliseconds: performance.now() - begin };
}

const root = document.querySelector("[data-zindari-app]");
if (root) globalThis.zindari = await start(root.dataset.zindariApp, root);
