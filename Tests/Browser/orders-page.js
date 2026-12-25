// Shared by the tests of the Orders example. Each test is a user of its own, so tests cannot see each other's orders.
export const userOf = (info) => `${info.project.name} ${info.testId.slice(-20)} ${info.repeatEachIndex}`;

// Sends a request with the page's cookies. Browsers name the origin themselves; this request has to do it here.
export async function ask(page, info, method, path, data) {
  const address = info.project.metadata.ordersServer;
  return page.request.fetch(new URL(path, address).href, { method, data, headers: { origin: new URL(address).origin } });
}

export async function logIn(page, info, name = userOf(info)) {
  const answer = await ask(page, info, "POST", "/api/session", { name });
  if (!answer.ok()) throw new Error(`Logging in failed with status ${answer.status()}`);
}
