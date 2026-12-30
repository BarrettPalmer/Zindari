// The development server, with builds that only write a page. Scripts/dev.mjs connects it to the real ones.
import { createServer } from "node:http";
import { mkdir, mkdtemp, rm, writeFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { expect, test as base } from "@playwright/test";
import { startDevelopment } from "../../Scripts/development/development.mjs";
import { explain } from "../../Scripts/development/processes.mjs";
import { isSource, watchSources } from "../../Scripts/development/watcher.mjs";

const POLICY = "default-src 'none'; script-src 'self'; connect-src 'self'";
const html = (text) => `<!doctype html><html lang="en"><head><title>Test</title></head><body><h1>${text}</h1></body></html>`;

const test = base.extend({
  folder: async ({}, use) => {
    const folder = await mkdtemp(join(tmpdir(), "zindari-development-"));
    await use(folder);
    await rm(folder, { recursive: true });
  },
  // Starts a development server. `build` decides what each build does.
  start: async ({ folder }, use) => {
    const running = [];
    await use(async (build, options = {}) => {
      const development = await startDevelopment({ port: 0, site: folder, build, log: () => undefined, ...options });
      running.push(development);
      return development;
    });
    for (const development of running) await development.close();
  },
});

test("a page follows each build, and shows why one failed", async ({ page, folder, start }) => {
  let next = async () => writeFile(join(folder, "index.html"), html("First"));
  const development = await start(() => next());
  await page.goto(development.address);
  await expect(page.getByText("Building")).toBeVisible();
  await development.rebuild();
  await expect(page.getByRole("heading", { name: "First" })).toBeVisible();

  next = async () => { throw new Error("Page.swift:1:1: error: <b>wrong</b>"); };
  await development.rebuild();
  await expect(page.getByRole("alert")).toHaveText("Page.swift:1:1: error: <b>wrong</b>");
  await expect(page.getByRole("heading", { name: "First" })).toBeVisible();

  next = async () => writeFile(join(folder, "index.html"), html("Second"));
  await development.rebuild();
  await expect(page.getByRole("heading", { name: "Second" })).toBeVisible();
  await expect(page.getByRole("alert")).toHaveCount(0);
});

test("a page that was loaded before the last build catches up", async ({ page, folder, start }) => {
  let text = "Old";
  const development = await start(() => writeFile(join(folder, "index.html"), html(text)));
  await development.rebuild();
  // The build finishes after the page was sent and before its script asks for news.
  let isFirst = true;
  await page.route("**/zindari-development.js*", async (route) => {
    if (isFirst) { isFirst = false; text = "New"; await development.rebuild(); }
    await route.continue();
  });
  await page.goto(development.address);
  await expect(page.getByRole("heading", { name: "New" })).toBeVisible();
});

test("changes during a build cause one more build", async ({ start }) => {
  let count = 0;
  let release;
  const development = await start(() => { count += 1; return new Promise((resolve) => { release = resolve; }); });
  const first = development.rebuild();
  for (let index = 0; index < 5; index += 1) development.rebuild();
  expect(count).toBe(1);
  release();
  await expect.poll(() => count).toBe(2);
  release();
  await first;
  expect(count).toBe(2);
});

test("an application's own server answers, with its policy and its cookies", async ({ page, start }) => {
  const seen = [];
  const server = createServer((request, response) => {
    seen.push({ method: request.method, host: request.headers.host, cookie: request.headers.cookie });
    response.writeHead(200, { "content-type": "text/html; charset=utf-8", "set-cookie": "a=1; HttpOnly", "content-security-policy": POLICY })
      .end(html("Grüße"));
  });
  await new Promise((ready) => server.listen(0, "127.0.0.1", ready));
  let fails = true;
  const development = await start(async () => { if (fails) throw new Error("broken"); }, { target: server.address().port });
  await page.goto(development.address);
  await expect(page.getByRole("heading", { name: "Grüße" })).toBeVisible();
  await development.rebuild();
  await expect(page.getByRole("alert")).toHaveText("broken");
  fails = false;
  await Promise.all([page.waitForEvent("load"), development.rebuild()]);
  await expect(page.getByRole("alert")).toHaveCount(0);
  expect(seen.at(-1)).toEqual({ method: "GET", host: new URL(development.address).host, cookie: "a=1" });
  server.closeAllConnections();
  server.close();
  await page.goto(development.address);
  await expect(page.getByText("Building")).toBeVisible();
});

test("only this computer's own names and the site's files are served", async ({ request, folder, start }) => {
  await mkdir(join(folder, "site"));
  await writeFile(join(folder, "secret.txt"), "secret");
  const development = await start(async () => undefined, { site: join(folder, "site") });
  expect((await request.get(development.address, { headers: { host: "evil.example" } })).status()).toBe(403);
  for (const path of ["%2e%2e/secret.txt", "..%2fsecret.txt", "%", "%00"]) {
    const answer = await request.get(development.address + path);
    expect(answer.ok(), path).toBe(false);
    expect(await answer.text()).not.toContain("secret");
  }
});

test("only changes of sources count, and several are one change", async ({ folder }) => {
  expect(["Sources/A/Page.swift", "Runtime/x.js"].every(isSource)).toBe(true);
  expect(["a/.build/x.swift", "dist/a/x.js", ".git/index", "a/notes.txt", "node_modules/a.js"].some(isSource)).toBe(false);
  let count = 0;
  const watcher = watchSources([folder], () => { count += 1; });
  // The system needs a moment before it reports changes.
  await expect(async () => {
    await writeFile(join(folder, "A.swift"), "");
    await expect.poll(() => count, { timeout: 500 }).toBeGreaterThan(0);
  }).toPass();
  await new Promise((resolve) => setTimeout(resolve, 300));
  count = 0;
  for (const name of ["B.swift", "C.swift", "D.txt"]) await writeFile(join(folder, name), "");
  await expect.poll(() => count).toBe(1);
  watcher.close();
});

test("a failed build is reduced to its errors", () => {
  const error = "/a b/Page.swift:3:5: error: cannot find 'x' in scope";
  const output = `[1/2] Compiling\n\u001b[1m${error}\u001b[0m\n1 | let a = x\n${"-".repeat(3000)}\nmore\nmore\nend\n${error}\n1 | let b = x\n`;
  expect(explain(output).split(error)).toHaveLength(2);
  expect(explain(output)).not.toContain("Compiling");
  expect(explain("line\nlast line")).toContain("last line");
});
