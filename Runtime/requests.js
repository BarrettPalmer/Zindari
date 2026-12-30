// Sends the application's requests with fetch, and hands each response to `deliver(id, status, bytes)`.
const TIME_LIMIT = 60_000;
// The server marks the errors that an endpoint declares with this type. Their status is delivered with DECLARED added.
const FAILURE_TYPE = "application/vnd.zindari.failure+json";
const DECLARED = 0x10000;

export class Requests {
  #running = new Map();
  #deliver;

  constructor(deliver) {
    this.#deliver = deliver;
  }

  // `head` is a method and a path. `content` is JSON, or empty for a request without content.
  async start(id, head, content) {
    const [method, path] = head.split(" ");
    const controller = new AbortController();
    this.#running.set(id, controller);
    const timer = setTimeout(() => controller.abort(), TIME_LIMIT);
    const { status, bytes } = await receive(method, path, content, controller.signal);
    clearTimeout(timer);
    if (this.#running.delete(id)) this.#deliver(id, status, bytes);
  }

  cancel(id) {
    const controller = this.#running.get(id);
    this.#running.delete(id);
    controller?.abort();
  }
}

async function receive(method, path, content, signal) {
  try {
    const headers = { accept: "application/json" };
    if (content.length > 0) headers["content-type"] = "application/json";
    const body = content.length > 0 ? content : undefined;
    const response = await fetch(path, { method, headers, body, signal, credentials: "same-origin" });
    // A proxy or a login page may answer instead of the application. Its HTML is of no use to the application.
    const type = response.headers.get("content-type");
    const isDeclared = !response.ok && type?.startsWith(FAILURE_TYPE);
    const isExpected = isDeclared || type?.startsWith(response.ok ? "application/json" : "text/plain");
    const status = response.status + (isDeclared ? DECLARED : 0);
    return { status, bytes: new Uint8Array(isExpected ? await response.arrayBuffer() : 0) };
  } catch {
    // No connection, or the time limit. The browser's console shows the reason.
    return { status: 0, bytes: new Uint8Array() };
  }
}
