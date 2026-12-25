// The Orders example: a page that talks to a real Swift server through typed endpoints. Tests share the server's data, so
// each one uses its own titles.
import { expect, test } from "@playwright/test";

const API = "**/api/orders";
const press = (page, name) => page.getByRole("button", { name, exact: true }).click();
const orderNamed = (page, title) => page.getByRole("button", { name: `Delete ${title}`, exact: true });
const uniqueTitle = (info, text) => `${text} ${info.project.name} ${info.testId}-${info.repeatEachIndex}`;

async function open(page, info) {
  page.failures = [];
  page.on("pageerror", (error) => page.failures.push(error.message));
  await page.goto(info.project.metadata.ordersServer);
  await expect(page.getByRole("heading", { name: "Orders" })).toBeVisible();
  // The heading comes from the server. The application starts a moment later.
  await page.waitForFunction(() => globalThis.zindari !== undefined);
  await expect(page.getByText("Loading", { exact: true })).toHaveCount(0);
}

async function add(page, title) {
  await page.getByLabel("Title").fill(title);
  await press(page, "Add order");
}

test("an order travels to the server and back", async ({ page }, info) => {
  const title = uniqueTitle(info, "<b>Tea</b> & é 👩‍👩‍👧 \"\\");
  await open(page, info);
  await add(page, title);
  await expect(orderNamed(page, title)).toBeVisible();
  await expect(page.getByLabel("Title")).toHaveValue("");
  await page.reload();
  await orderNamed(page, title).click();
  await expect(orderNamed(page, title)).toHaveCount(0);
  await page.reload();
  await expect(page.getByText("Loading", { exact: true })).toHaveCount(0);
  await expect(orderNamed(page, title)).toHaveCount(0);
  expect(page.failures).toEqual([]);
});

test("the server's refusal is shown, and correct input works afterwards", async ({ page }, info) => {
  const title = uniqueTitle(info, "Second try");
  await open(page, info);
  await add(page, "   ");
  await expect(page.getByText("A title needs 1 to 100 characters.")).toBeVisible();
  await add(page, title);
  await expect(orderNamed(page, title)).toBeVisible();
  await expect(page.getByText("A title needs 1 to 100 characters.")).toHaveCount(0);
});

test("an order that somebody else deleted gives an explanation", async ({ page }, info) => {
  const title = uniqueTitle(info, "Shared");
  await open(page, info);
  await add(page, title);
  await expect(orderNamed(page, title)).toBeVisible();
  const { id } = (await (await page.request.get(new URL("/api/orders", page.url()).href)).json()).find((order) => order.title === title);
  expect((await page.request.delete(new URL(`/api/orders/${id}`, page.url()).href)).ok()).toBe(true);
  await orderNamed(page, title).click();
  await expect(page.getByText("This order does not exist any more.")).toBeVisible();
});

test("a lost connection is shown, and reloading recovers", async ({ page }, info) => {
  await open(page, info);
  await page.route(API, (route) => route.abort());
  await press(page, "Reload");
  await expect(page.getByText("The server cannot be reached.")).toBeVisible();
  await page.unroute(API);
  await press(page, "Reload");
  await expect(page.getByText("The server cannot be reached.")).toHaveCount(0);
  expect(page.failures).toEqual([]);
});

for (const [name, answer] of [
  ["a login page", { status: 200, contentType: "text/html", body: "<h1>Log in</h1>" }],
  ["other JSON", { status: 200, contentType: "application/json", body: '{"orders":[]}' }],
  ["a proxy's error page", { status: 502, contentType: "text/html", body: "<h1>Bad gateway</h1>" }],
]) {
  test(`${name} instead of an answer is a problem, not a crash`, async ({ page }, info) => {
    await open(page, info);
    await page.route(API, (route) => route.fulfill(answer));
    await press(page, "Reload");
    await expect(page.getByText("Something went wrong.")).toBeVisible();
    await expect(page.getByText(/Log in|Bad gateway/)).toHaveCount(0);
    expect(page.failures).toEqual([]);
  });
}

test("pressing twice creates one order", async ({ page }, info) => {
  const title = uniqueTitle(info, "Once");
  await open(page, info);
  await page.getByLabel("Title").fill(title);
  await page.getByRole("button", { name: "Add order" }).evaluate((button) => { button.click(); button.click(); });
  await expect(orderNamed(page, title)).toHaveCount(1);
  const orders = await (await page.request.get(new URL("/api/orders", page.url()).href)).json();
  expect(orders.filter((order) => order.title === title)).toHaveLength(1);
});

test("a slow old answer does not replace a newer one", async ({ page }, info) => {
  await open(page, info);
  let count = 0;
  await page.route(API, async (route) => {
    count += 1;
    const title = count === 1 ? "Old answer" : "New answer";
    if (count === 1) await new Promise((resolve) => setTimeout(resolve, 500));
    // The page may have cancelled the first request already.
    await route.fulfill({ json: [{ id: 1, title }] }).catch(() => undefined);
  });
  await press(page, "Reload");
  await press(page, "Reload");
  await expect(orderNamed(page, "New answer")).toBeVisible();
  await page.waitForTimeout(700);
  await expect(orderNamed(page, "New answer")).toBeVisible();
  await expect(orderNamed(page, "Old answer")).toHaveCount(0);
});

test("a form on another website cannot create an order", async ({ page }, info) => {
  const title = uniqueTitle(info, "Forged");
  await open(page, info);
  const answer = await page.request.post(new URL("/api/orders", page.url()).href, {
    headers: { "content-type": "text/plain" }, data: JSON.stringify({ title }),
  });
  expect(answer.status()).toBe(415);
});

test("many requests leave nothing behind", async ({ page }, info) => {
  await open(page, info);
  await page.route(API, (route) => route.fulfill({ json: [{ id: 1, title: "Same" }] }));
  const reloads = (times) => page.evaluate(async (count) => {
    const button = [...document.querySelectorAll("button")].find((one) => one.textContent === "Reload");
    for (let index = 0; index < count; index += 1) {
      button.click();
      if (index % 2) await new Promise((resolve) => setTimeout(resolve, 5));
    }
  }, times);
  const settled = async () => {
    await expect(orderNamed(page, "Same")).toBeVisible();
    await expect(page.getByText("Loading", { exact: true })).toHaveCount(0);
    return page.evaluate(() => globalThis.zindari.resources());
  };
  await reloads(100);
  const before = await settled();
  await reloads(300);
  expect(await settled()).toEqual(before);
});
