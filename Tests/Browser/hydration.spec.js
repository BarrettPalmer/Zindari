// The browser takes over pages that the Orders server rendered. Tests change the server's page on its way to the browser.
import { expect, test } from "@playwright/test";
import { ask, logIn } from "./orders-page.js";

const orders = [1, 2, 3].map((id) => ({ id, title: `Order ${id}` }));
const press = (page, name) => page.getByRole("button", { name, exact: true }).click();
const rows = (page) => page.getByRole("button", { name: /^Delete/ });
const unchanged = { created: 0, changed: 0, moved: 0, removed: 0 };

const row = (order, number) => `<div class="zindari-hstack" data-z="${number}"><a data-z="${number + 1}" `
  + `href="/orders/${order.id}">${order.title}</a><button type="button" data-z="${number + 2}">Delete ${order.title}</button></div>`;

// Opens the list with known orders. `change` edits the HTML. The application waits until the returned function is called.
async function open(page, info, change = (html) => html) {
  page.failures = [];
  page.on("pageerror", (error) => page.failures.push(error.message));
  let release;
  const gate = new Promise((resolve) => { release = resolve; });
  await page.route("**/app.wasm", async (route) => { await gate; await route.continue(); });
  await page.route("**/api/orders", (route) =>
    (route.request().method() === "GET" ? route.fulfill({ json: orders }) : route.continue()));
  await logIn(page, info);
  const address = info.project.metadata.ordersServer;
  await page.route(address, async (route) => {
    const response = await route.fetch();
    await route.fulfill({ response, body: change(withKnownOrders(await response.text())) });
  });
  await page.goto(address);
  await page.evaluate(() => {
    globalThis.before = [...document.querySelectorAll("main *")];
    globalThis.changes = [];
    new MutationObserver((records) => globalThis.changes.push(...records.map((record) => record.type)))
      .observe(document.querySelector("main"), { subtree: true, childList: true, characterData: true, attributes: true });
  });
  return async () => {
    release();
    await page.waitForFunction(() => globalThis.zindari !== undefined);
    return page.evaluate(() => globalThis.zindari.hydration);
  };
}

// The user has no orders yet. This adds fixed ones, numbered as Swift does.
function withKnownOrders(html) {
  const list = /(<div class="zindari-vstack" data-z="\d+">).*?<!--z(\d+)--><\/div>((?:<!--z\d+-->)+<\/main>)/s.exec(html);
  if (!list) throw new Error("The server's page has no list of orders");
  const first = Number(list[2]) + 1;
  const content = orders.map((order, index) => row(order, first + 3 * index)).join("");
  const start = /(id="zindari-data">)(.*?)(<\/script>)/s;
  const data = JSON.stringify({ ...JSON.parse(start.exec(html)[2]), orders });
  return html.replace(list[0], `${list[1]}${content}<!--z${list[2]}--></div>${list[3]}`)
    .replace(start, (_, before, old, after) => before + data + after);
}

// Mounts the same data from nothing beside the page, and compares.
async function expectSameAsFreshMount(page) {
  const [hydrated, fresh] = await page.evaluate(async () => {
    const clean = (root) => {
      const copy = root.cloneNode(true);
      for (const node of copy.querySelectorAll("*")) for (const name of ["data-z", "value"]) node.removeAttribute(name);
      return copy.innerHTML.replace(/<!--z\d+-->/g, "");
    };
    const { start } = await import("/zindari-runtime.js");
    const root = document.createElement("main");
    document.body.append(root);
    await start("/app.wasm", root);
    const result = [clean(document.querySelector("main")), clean(root)];
    root.remove();
    return result;
  });
  expect(hydrated).toBe(fresh);
}

test("takes over every node and changes nothing", async ({ page }, info) => {
  const report = await (await open(page, info))();
  expect(report).toEqual({ adopted: report.adopted, ...unchanged });
  expect(report.adopted).toBeGreaterThan(15);
  expect(await page.evaluate(() => globalThis.changes)).toEqual([]);
  await expectSameAsFreshMount(page);
  expect(page.failures).toEqual([]);
});

test("a page can be read before the application starts, and without JavaScript", async ({ browser }, info) => {
  const context = await browser.newContext({ javaScriptEnabled: false });
  const page = await context.newPage();
  const title = "Plain <i>text</i>";
  await logIn(page, info);
  const { id } = await (await ask(page, info, "POST", "/api/orders", { title })).json();
  await page.goto(info.project.metadata.ordersServer);
  await page.getByRole("link", { name: title }).click();
  await expect(page.getByRole("heading", { name: `Order ${id}` })).toBeVisible();
  await expect(page).toHaveTitle(`Order ${id}`);
  await expect(page.getByText(title)).toBeVisible();
  await context.close();
});

test("typing and pressing before the start count, once", async ({ page }, info) => {
  const title = "Early";
  let created = 0;
  page.on("request", (request) => { created += request.method() === "POST" ? 1 : 0; });
  const start = await open(page, info);
  await page.getByLabel("Title").fill(title);
  await press(page, "Add order");
  const answer = page.waitForResponse((response) => response.request().method() === "POST");
  await start();
  expect((await (await answer).json()).title).toBe(title);
  await expect(page.getByLabel("Title")).toHaveValue("");
  expect(created).toBe(1);
  expect(page.failures).toEqual([]);
});

test("keeps typed text, focus and cursor", async ({ page }, info) => {
  const start = await open(page, info);
  const field = page.getByLabel("Title");
  await field.fill("Grace Hopper");
  await field.evaluate((input) => input.setSelectionRange(3, 5));
  await start();
  await expect(field).toHaveValue("Grace Hopper");
  await expect(field).toBeFocused();
  expect(await field.evaluate((input) => [input.selectionStart, input.selectionEnd])).toEqual([3, 5]);
});

test("does not keep text that was typed under another label", async ({ page }, info) => {
  const start = await open(page, info, (html) => html.replace('aria-label="Title"', 'aria-label="Password"'));
  await page.getByLabel("Password").fill("secret");
  await start();
  await expect(page.getByLabel("Title")).toHaveValue("");
});

for (const [name, change] of [
  ["other text", (html) => html.replace(">Order 2</a>", ">Another title</a>")],
  ["another link", (html) => html.replace('href="/orders/2"', 'href="/orders/9"')],
  ["another kind of node", (html) => html.replace(/<h1( data-z="\d+")>Orders<\/h1>/, "<p$1>Orders</p>")],
  ["a missing row", (html) => html.replace(/<div class="zindari-hstack"((?!<\/div>).)*Order 2.*?<\/div>/s, "")],
  ["an extra row", (html) => html.replace(/<!--z\d+--><\/div>(?=(?:<!--z\d+-->)+<\/main>)/, (end) => row({ id: 9, title: "Extra" }, 900) + end)],
  ["rows in another order", (html) => html.replace(/(<div class="zindari-hstack"[^>]*><a .*?<\/div>)(.*?)(?=<!--)/s, "$2$1")],
  ["added whitespace", (html) => html.replaceAll("><", ">\n  <")],
  ["removed comments", (html) => html.replace(/<!--z\d+-->/g, "")],
  ["shifted numbers", (html) => html.replace(/data-z="(\d+)"/g, (_, number) => `data-z="${Number(number) + 1}"`)],
]) {
  test(`repairs a page with ${name}`, async ({ page }, info) => {
    const report = await (await open(page, info, change))();
    expect(report.created + report.changed + report.moved + report.removed).toBeGreaterThan(0);
    await expect(rows(page)).toHaveText(orders.map((order) => `Delete ${order.title}`));
    await expectSameAsFreshMount(page);
    await press(page, "Reload");
    await expect(rows(page)).toHaveCount(3);
    expect(page.failures).toEqual([]);
  });
}

test("a page without its data stops with a notice", async ({ page }, info) => {
  const start = await open(page, info, (html) => html.replace(/<script type="application\/json".*?<\/script>/s, ""));
  await start().catch(() => undefined);
  await expect(page.getByRole("alert")).toContainText("This page stopped working");
  expect(page.failures[0]).toContain("without the data that the application needs");
});

test("returning to the first page loads it again", async ({ page }, info) => {
  await (await open(page, info))();
  await page.getByRole("link", { name: "Order 1", exact: true }).click();
  await expect(page.getByRole("heading", { name: "Order 1" })).toBeVisible();
  const again = page.waitForRequest((request) => request.url().endsWith("/api/orders"));
  await page.getByRole("link", { name: "All orders" }).click();
  await again;
  await expect(rows(page)).toHaveCount(3);
  expect(page.failures).toEqual([]);
});

test("nodes from the server are released like any others", async ({ page }, info) => {
  await (await open(page, info))();
  const visit = async () => {
    await page.getByRole("link", { name: "Order 1", exact: true }).click();
    await page.getByRole("link", { name: "All orders" }).click();
    await expect(rows(page)).toHaveCount(3);
    return page.evaluate(() => { const { nodes, listeners } = globalThis.zindari.resources(); return { nodes, listeners }; });
  };
  const start = await page.evaluate(() => globalThis.zindari.resources());
  const first = await visit();
  expect(first).toEqual({ nodes: start.nodes, listeners: start.listeners });
  expect(await visit()).toEqual(first);
});

test("an order that does not exist is not found", async ({ page }, info) => {
  await logIn(page, info);
  const answer = await page.goto(new URL("orders/999999", info.project.metadata.ordersServer).href);
  expect(answer.status()).toBe(404);
});
