// Tests Scripts/create.mjs. With --web, also builds, tests and runs both new applications as their READMEs say, and
// opens them in real browsers. That needs the toolchain and the packages of Tests/Browser.
import assert from "node:assert/strict";
import { execFileSync, spawn, spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from "node:fs";
import { createRequire } from "node:module";
import { createServer } from "node:net";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";
import { createApplication } from "./create.mjs";

const root = fileURLToPath(new URL("..", import.meta.url)).replace(/\/$/, "");
// The space is on purpose: paths with one must work everywhere.
const scratch = mkdtempSync(join(tmpdir(), "zindari create "));
after(() => rmSync(scratch, { recursive: true, force: true }));

const create = (options, script = join(root, "Scripts/create.mjs")) =>
  spawnSync(process.execPath, [script, ...options], { encoding: "utf8" });

function refuses(folder, reason) {
  const result = create([folder]);
  assert.equal(result.status, 1, `${folder} was accepted`);
  assert.match(result.stderr, reason);
}

test("refuses names that cannot be a Swift module", () => {
  const names = {
    "1app": /does not start with a digit/, "my app": /only letters/, "my-app": /only letters/, "café": /only letters/,
    _: /only letters/, class: /Swift keyword/, Self: /Swift keyword/, ["a".repeat(101)]: /longer than 100/,
    ZindariUI: /Zindari has a module/, zindariweb: /Zindari has a module/, CZindariWebBridge: /Zindari has a module/,
    ZindariPostgres: /Zindari has a module/, Foundation: /has a module with this name/, main: /has a module/,
  };
  for (const [name, reason] of Object.entries(names)) {
    refuses(join(scratch, "names", name), reason);
    assert.equal(existsSync(join(scratch, "names", name)), false, name);
  }
});

test("refuses a folder that is not empty, and leaves it alone", () => {
  const folder = join(scratch, "Occupied");
  mkdirSync(folder);
  writeFileSync(join(folder, "Package.swift"), "mine");
  refuses(folder, /is not empty/);
  assert.deepEqual(readdirSync(folder), ["Package.swift"]);
  assert.equal(readFileSync(join(folder, "Package.swift"), "utf8"), "mine");
});

test("refuses a name that a file already has", () => {
  const file = join(scratch, "Taken");
  writeFileSync(file, "mine");
  refuses(file, /is not a folder/);
  assert.equal(readFileSync(file, "utf8"), "mine");
});

test("refuses a folder inside the checkout", () => {
  refuses(join(root, "Examples", "NewApplication"), /inside the Zindari checkout/);
  assert.equal(existsSync(join(root, "Examples", "NewApplication")), false);
});

test("never replaces a file that appears while it writes", () => {
  const folder = join(scratch, "Raced");
  const write = (path, content, options) => {
    writeFileSync(path, "theirs");
    writeFileSync(path, content, options);
  };
  assert.throws(() => createApplication(folder, { write }), /EEXIST[\s\S]*No file was written/);
  assert.equal(readFileSync(join(folder, ".gitignore"), "utf8"), "theirs");
});

test("says what was written when writing fails", () => {
  let count = 0;
  const write = (...file) => {
    if (++count === 3) throw new Error("disk full");
    writeFileSync(...file);
  };
  assert.throws(
    () => createApplication(join(scratch, "Partial"), { write }),
    /disk full\nWritten and left in place:\n {2}\.gitignore\n {2}README\.md$/,
  );
});

test("fills in every template of both forms", () => {
  const left = /Starter|ZINDARI_CHECKOUT|WEB_PRODUCT|\.\.\/\.\.|<!--/;
  for (const server of [false, true]) {
    const folder = join(scratch, server ? "FilledServer" : "Filled");
    mkdirSync(folder);
    for (const path of createApplication(folder, { server })) {
      if (path !== "Package.resolved") assert.doesNotMatch(readFileSync(join(folder, path), "utf8"), left, path);
    }
  }
});

test("writes the path of a checkout with spaces and quotes correctly", () => {
  const checkout = join(scratch, `zindari's "own" $HOME`);
  for (const folder of ["Scripts", "Sources", "Adapters"]) {
    cpSync(join(root, folder), join(checkout, folder), { recursive: true, filter: (path) => !path.endsWith(".build") });
  }
  const folder = join(scratch, "Quoted");
  assert.equal(create([folder], join(checkout, "Scripts/create.mjs")).status, 0);
  const real = execFileSync("pwd", ["-P"], { cwd: checkout, encoding: "utf8" }).trim();
  const manifest = readFileSync(join(folder, "Package.swift"), "utf8");
  assert.ok(manifest.includes(`path: "${real.replaceAll('"', '\\"')}"`), manifest);
  const assignment = /^ZINDARI=.*$/m.exec(readFileSync(join(folder, "README.md"), "utf8"))[0];
  const shell = execFileSync("bash", ["-c", `${assignment}; printf %s "$ZINDARI"`], { encoding: "utf8" });
  assert.equal(shell, real);
});

test("explains how to use it", () => {
  for (const options of [[], ["--unknown"], [join(scratch, "A"), join(scratch, "B")]]) {
    const result = create(options);
    assert.equal(result.status, 64);
    assert.match(result.stderr, /^Usage:/);
  }
});

// The commands in the README: those to build and test, and the one that runs the application until it is stopped.
function commandsIn(folder) {
  const readme = readFileSync(join(folder, "README.md"), "utf8");
  return [...readme.matchAll(/^```sh\n([\s\S]*?)^```/gm)].map((match) => match[1]);
}

const freePort = () => new Promise((ready) => {
  const server = createServer().listen(0, "127.0.0.1", () => {
    const { port } = server.address();
    server.close(() => ready(port));
  });
});

async function answered(address, child) {
  for (let attempt = 0; attempt < 1200; attempt += 1) {
    assert.equal(child.exitCode, null, "the application stopped");
    // Refused until the application listens.
    const response = await fetch(address).catch(() => undefined);
    if (response) return;
    await new Promise((ready) => setTimeout(ready, 250));
  }
  throw new Error(`nothing answers at ${address}`);
}

async function whileRunning(folder, use) {
  const [build, run] = commandsIn(folder);
  execFileSync("bash", ["-ec", build], { cwd: folder, stdio: "inherit" });
  const port = await freePort();
  // The run commands continue in the shell that was set up. A group of its own, so that stopping it stops everything.
  const setUp = build.slice(0, build.indexOf("swift test"));
  const child = spawn("bash", ["-ec", `${setUp}${run}`], {
    cwd: folder, env: { ...process.env, PORT: `${port}` }, stdio: "inherit", detached: true,
  });
  const stopped = new Promise((done) => child.once("exit", done));
  try {
    const address = `http://127.0.0.1:${port}/`;
    await answered(address, child);
    await use(address);
  } finally {
    if (child.exitCode === null && child.signalCode === null) process.kill(-child.pid, "SIGTERM");
    await stopped;
  }
}

async function inBrowsers(address, use) {
  const playwright = createRequire(join(root, "Tests/Browser/package.json"))("@playwright/test");
  for (const [type, options] of [["chromium", { channel: "chrome" }], ["firefox", {}], ["webkit", {}]]) {
    const browser = await playwright[type].launch(options);
    try {
      const page = await browser.newPage();
      const failures = [];
      page.on("pageerror", (error) => failures.push(error.message));
      await page.goto(address);
      await page.waitForFunction(() => globalThis.zindari !== undefined);
      await use(page, playwright.expect);
      assert.deepEqual(failures, [], type);
    } finally {
      await browser.close();
    }
  }
}

async function pressCounter(page, expect) {
  await expect(page.getByRole("heading")).toBeVisible();
  await expect(page.getByText("Pressed: 0")).toBeVisible();
  await page.getByRole("button", { name: "Press" }).click();
  await expect(page.getByText("Pressed: 1")).toBeVisible();
}

async function useServer(page, expect) {
  const report = await page.evaluate(() => globalThis.zindari.hydration);
  assert.equal(report.created + report.changed + report.moved + report.removed, 0, JSON.stringify(report));
  await expect(page.getByText("Hello, rendered on the server")).toBeVisible();
  await page.getByRole("button", { name: "Ask the server" }).click();
  await expect(page.getByText("Hello from the endpoint")).toBeVisible();
  await pressCounter(page, expect);
}

async function checkServer(address) {
  const html = await (await fetch(address)).text();
  assert.match(html, /Hello, rendered on the server[\s\S]*Pressed: 0/);
  const answer = await (await fetch(`${address}api/greeting`)).json();
  assert.deepEqual(answer, { message: "Hello from the endpoint" });
  await inBrowsers(address, useServer);
}

if (process.argv.includes("--web")) {
  test("a new browser application builds, passes its test and works", { timeout: 900_000 }, async () => {
    const folder = join(scratch, "with space", "Hello");
    createApplication(folder);
    await whileRunning(folder, (address) => inBrowsers(address, pressCounter));
  });

  test("a new application with a server builds, passes its tests and works", { timeout: 1_800_000 }, async () => {
    const folder = join(scratch, "with space", "Served");
    createApplication(folder, { server: true });
    await whileRunning(folder, checkServer);
    const versions = (path) => JSON.parse(readFileSync(path, "utf8")).pins;
    const tested = versions(join(root, "Adapters/ZindariHummingbird/Package.resolved"));
    assert.deepEqual(versions(join(folder, "Package.resolved")), tested);
  });
}
