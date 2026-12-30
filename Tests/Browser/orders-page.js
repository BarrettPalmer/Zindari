import { readFile } from "node:fs/promises";

// Shared by the tests of the Orders example. Each test is a user of its own, so tests cannot see each other's orders.
export const userOf = (info) => `${info.project.name}-${info.testId.slice(-20)}-${info.repeatEachIndex}@example.com`;

// Sends a request with the page's cookies. Browsers name the origin themselves; this request has to do it here.
export async function ask(page, info, method, path, data) {
  const address = info.project.metadata.ordersServer;
  return page.request.fetch(new URL(path, address).href, { method, data, headers: { origin: new URL(address).origin } });
}

// The newest code for this address. Only a server with EMAIL_DELIVERY=log writes codes to its log.
export async function codeFor(info, address) {
  const file = info.project.metadata.ordersLog;
  if (!file) throw new Error("ORDERS_LOG must name the file with the output of the server in ORDERS_SERVER");
  // The log of a container arrives a moment later.
  for (let attempt = 0; attempt < 100; attempt += 1) {
    const message = (await readFile(file, "utf8")).split(`Email to ${address}: `).slice(1).at(-1);
    const code = /Your code is (\d{8})\./.exec(message ?? "")?.[1];
    if (code) return code;
    await new Promise((resolve) => setTimeout(resolve, 100));
  }
  throw new Error(`The server's log has no code for ${address}`);
}

// Asks for a code. Returns what the browser has to send with it.
export async function requestCode(page, info, address = userOf(info)) {
  const answer = await ask(page, info, "POST", "/api/login-codes", { address });
  if (!answer.ok()) throw new Error(`Asking for a code failed with status ${answer.status()}`);
  return answer.json();
}

export async function logIn(page, info, address = userOf(info)) {
  const pending = await requestCode(page, info, address);
  const answer = await ask(page, info, "POST", "/api/session", { pending, code: await codeFor(info, address) });
  if (!answer.ok()) throw new Error(`Logging in failed with status ${answer.status()}`);
}
