// The Orders server sends the compressed files of the web build, and a browser does not load them a second time.
import { readFileSync } from "node:fs";
import { createServer, request } from "node:http";
import { join } from "node:path";
import { expect, test } from "@playwright/test";
import { logIn } from "./orders-page.js";

const build = (info) => join(info.config.rootDir, `../../Examples/Orders/dist/OrdersClient-${info.project.metadata.variant}`);
const size = (info, path) => readFileSync(join(build(info), path)).length;

// Stands between the browser and the server, and notes what the server really sent. What browsers report about their own
// transfers differs between them.
async function record(target) {
  const sent = [];
  const proxy = createServer((incoming, outgoing) => {
    const forwarded = request(new URL(incoming.url, target), { method: incoming.method, headers: incoming.headers });
    forwarded.on("response", (answer) => {
      const entry = { path: incoming.url, status: answer.statusCode, encoding: answer.headers["content-encoding"], bytes: 0 };
      sent.push(entry);
      answer.on("data", (part) => { entry.bytes += part.length; });
      outgoing.writeHead(answer.statusCode, answer.headers);
      answer.pipe(outgoing);
    });
    incoming.pipe(forwarded);
  });
  await new Promise((resolve) => proxy.listen(0, "127.0.0.1", resolve));
  const close = () => { proxy.closeAllConnections(); proxy.close(); };
  return { address: `http://127.0.0.1:${proxy.address().port}/`, sent, close };
}

// Opens the page and returns what the server sent for the files of the web build.
async function visit(page, proxy) {
  const before = proxy.sent.length;
  await page.goto(proxy.address);
  // The application exists once app.wasm arrived, was unpacked and ran.
  await page.waitForFunction(() => globalThis.zindari !== undefined);
  await expect(page.getByText("Loading", { exact: true })).toHaveCount(0);
  return proxy.sent.slice(before).filter((entry) => entry.path !== "/" && !entry.path.startsWith("/api/"));
}

const total = (files) => files.reduce((sum, file) => sum + file.bytes, 0);

// The private windows of Playwright's WebKit keep nothing that a script fetched, so app.wasm would be loaded again whatever
// the server answers. A profile on disk, as Safari has, keeps it.
async function open({ page, browserName, playwright }, info) {
  if (browserName !== "webkit") return { page, close: async () => {} };
  const profile = await playwright.webkit.launchPersistentContext(info.outputPath("profile"));
  return { page: await profile.newPage(), close: () => profile.close() };
}

test("the first visit loads compressed files, and the next one does not load them again", async ({ page: usual, browserName, playwright }, info) => {
  const { page, close } = await open({ page: usual, browserName, playwright }, info);
  const failures = [];
  page.on("pageerror", (error) => failures.push(error.message));
  const proxy = await record(info.project.metadata.ordersServer);
  try {
    // Cookies belong to a host name, not to a port, so the proxy gets the session too.
    await logIn(page, info);

    const first = await visit(page, proxy);
    expect(first.map((file) => file.path)).toEqual(expect.arrayContaining(["/app.wasm", "/zindari-runtime.js", "/zindari.css"]));
    for (const file of first) {
      expect(file, file.path).toMatchObject({ status: 200, encoding: "gzip", bytes: size(info, `${file.path}.gz`) });
    }

    const second = await visit(page, proxy);
    // A file that the browser takes from its cache without asking does not appear at all.
    for (const file of second) expect(file, file.path).toMatchObject({ status: 304, bytes: 0 });
    await page.getByLabel("Title").fill("From the cache");
    await page.getByRole("button", { name: "Add order", exact: true }).click();
    await expect(page.getByRole("button", { name: "Delete From the cache", exact: true })).toBeVisible();
    expect(failures).toEqual([]);

    const unpacked = first.reduce((sum, file) => sum + size(info, file.path), 0);
    console.log(`${info.project.name}: files ${unpacked} bytes, first visit ${total(first)}, next visit ${total(second)}`);
  } finally {
    await close();
    proxy.close();
  }
});

test("the server answers 304 only for the form the client would get", async ({ page }, info) => {
  const address = new URL("/app.wasm", info.project.metadata.ordersServer).href;
  const get = (headers) => page.request.get(address, { headers });
  const compressed = await get({ "accept-encoding": "gzip" });
  expect(compressed.headers()["content-encoding"]).toBe("gzip");
  const plain = await get({ "accept-encoding": "gzip;q=0" });
  expect(plain.headers()["content-encoding"]).toBeUndefined();
  expect((await plain.body()).length).toBe(size(info, "app.wasm"));
  const tag = compressed.headers().etag;
  expect(tag).not.toBe(plain.headers().etag);

  const current = await get({ "accept-encoding": "gzip", "if-none-match": tag });
  expect(current.status()).toBe(304);
  expect(current.headers()).toMatchObject({ etag: tag, vary: "accept-encoding", "cache-control": "no-cache" });
  expect((await current.body()).length).toBe(0);
  expect((await get({ "accept-encoding": "identity", "if-none-match": tag })).status()).toBe(200);
});
