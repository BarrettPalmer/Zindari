const WASI_SUCCESS = 0;
const WASI_EBADF = 8;
const WASI_ENOSYS = 52;

// Prints what the application writes to standard output and standard error.
function writeOutput(view, note, descriptor, vectors, count, writtenAddress) {
  const decoder = new TextDecoder();
  let written = 0;
  let text = "";
  for (let index = 0; index < count; index += 1) {
    const address = view.getUint32(vectors + index * 8, true);
    const length = view.getUint32(vectors + index * 8 + 4, true);
    text += decoder.decode(new Uint8Array(view.buffer, address, length));
    written += length;
  }
  view.setUint32(writtenAddress, written, true);
  if (descriptor === 2) note(text.trim());
  if (text.trim()) (descriptor === 2 ? console.error : console.log)(text.trimEnd());
  return WASI_SUCCESS;
}

// Swift's standard library needs a few WASI calls. Everything else reports "not supported".
export function makeWASI(module, memory, note) {
  const supported = {
    random_get(address, length) {
      const bytes = new Uint8Array(memory().buffer, address, length);
      const maximumRequest = 65536;
      for (let start = 0; start < length; start += maximumRequest) {
        crypto.getRandomValues(bytes.subarray(start, start + maximumRequest));
      }
      return WASI_SUCCESS;
    },
    fd_write: (...parameters) => writeOutput(new DataView(memory().buffer), note, ...parameters),
    // There are no preopened directories, arguments or environment variables in a browser.
    fd_prestat_get: () => WASI_EBADF,
    environ_get: () => WASI_SUCCESS,
    environ_sizes_get(countAddress, sizeAddress) {
      const view = new DataView(memory().buffer);
      view.setUint32(countAddress, 0, true);
      view.setUint32(sizeAddress, 0, true);
      return WASI_SUCCESS;
    },
    proc_exit(code) {
      throw new Error(`Zindari: application exited with code ${code}`);
    },
  };
  const functions = {};
  for (const { module: source, name } of WebAssembly.Module.imports(module)) {
    if (source === "wasi_snapshot_preview1") functions[name] = supported[name] ?? (() => WASI_ENOSYS);
  }
  return functions;
}
