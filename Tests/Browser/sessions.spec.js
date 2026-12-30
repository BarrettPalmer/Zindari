// Logging in, and what one user or another website can do with somebody else's session.
import { expect, test } from "@playwright/test";
import { ask, codeFor, logIn, requestCode, userOf } from "./orders-page.js";

const press = (page, name) => page.getByRole("button", { name, exact: true }).click();

test("logging in and out", async ({ page }, info) => {
  const failures = [];
  page.on("pageerror", (error) => failures.push(error.message));
  await page.goto(info.project.metadata.ordersServer);
  // Pressed at once, possibly before the application runs.
  await page.getByLabel("Email address").fill(` ${userOf(info).toUpperCase()} `);
  await press(page, "Send code");
  await expect(page.getByText(`We sent a code to ${userOf(info)}.`)).toBeVisible();
  await page.getByLabel("Code").fill(await codeFor(info, userOf(info)));
  await press(page, "Log in");
  await expect(page.getByRole("heading", { name: "Orders" })).toBeVisible();
  await expect(page.getByText(userOf(info), { exact: true })).toBeVisible();
  expect(await page.evaluate(() => document.cookie)).toBe("");

  await page.reload();
  await expect(page.getByRole("heading", { name: "Orders" })).toBeVisible();
  await press(page, "Log out");
  await expect(page.getByRole("heading", { name: "Log in" })).toBeVisible();
  await page.reload();
  await expect(page.getByRole("heading", { name: "Log in" })).toBeVisible();
  expect(failures).toEqual([]);
});

test("an address is checked by the server", async ({ page }, info) => {
  await page.goto(info.project.metadata.ordersServer);
  await press(page, "Send code");
  await expect(page.getByText("Please enter an email address such as name@example.com.")).toBeVisible();
});

test("a wrong code is refused, and the right one works afterwards", async ({ page }, info) => {
  const failures = [];
  page.on("pageerror", (error) => failures.push(error.message));
  await page.goto(info.project.metadata.ordersServer);
  await page.getByLabel("Email address").fill(userOf(info));
  await press(page, "Send code");
  await expect(page.getByLabel("Code")).toBeVisible();
  const code = await codeFor(info, userOf(info));
  await page.getByLabel("Code").fill(code.replace(/.$/, (digit) => (Number(digit) + 1) % 10));
  await press(page, "Log in");
  await expect(page.getByText("This code is wrong or no longer valid.")).toBeVisible();
  await press(page, "Start again");
  await expect(page.getByLabel("Email address")).toHaveValue("");
  await expect(page.getByLabel("Code")).toHaveCount(0);
  await page.getByLabel("Email address").fill(userOf(info));
  await press(page, "Send code");
  await expect(page.getByLabel("Code")).toHaveValue("");
  await expect.poll(() => codeFor(info, userOf(info))).not.toBe(code);
  await page.getByLabel("Code").fill(await codeFor(info, userOf(info)));
  await press(page, "Log in");
  await expect(page.getByRole("heading", { name: "Orders" })).toBeVisible();
  expect(failures).toEqual([]);
});

test("a code works only in the browser that asked for it, and once", async ({ page }, info) => {
  const pending = await requestCode(page, info);
  const code = await codeFor(info, userOf(info));
  const send = async (id) =>
    (await ask(page, info, "POST", "/api/session", { pending: { ...pending, id }, code })).status();
  expect(await send("0".repeat(64))).toBe(422);
  expect((await ask(page, info, "GET", "/api/orders")).status()).toBe(401);
  expect(await send(pending.id)).toBe(200);
  expect((await ask(page, info, "GET", "/api/orders")).status()).toBe(200);
  expect(await send(pending.id)).toBe(422);
});

test("nobody reaches the orders of somebody else", async ({ page, browser }, info) => {
  await logIn(page, info);
  const { id } = await (await ask(page, info, "POST", "/api/orders", { title: "Private" })).json();
  const context = await browser.newContext();
  const stranger = await context.newPage();
  const paths = [["GET", "/api/orders"], ["GET", `/api/orders/${id}`], ["DELETE", `/api/orders/${id}`]];
  for (const [method, path] of paths) expect((await ask(stranger, info, method, path)).status()).toBe(401);
  await logIn(stranger, info, `stranger-${userOf(info)}`);
  expect(await (await ask(stranger, info, "GET", "/api/orders")).json()).toEqual([]);
  for (const [method, path] of paths.slice(1)) expect((await ask(stranger, info, method, path)).status()).toBe(404);
  expect((await ask(stranger, info, "GET", `/orders/${id}`)).status()).toBe(404);
  expect((await ask(page, info, "GET", `/api/orders/${id}`)).ok()).toBe(true);
  await context.close();
});

test("a session that ended elsewhere gives an explanation", async ({ page }, info) => {
  await logIn(page, info);
  await page.goto(info.project.metadata.ordersServer);
  await ask(page, info, "DELETE", "/api/session");
  await press(page, "Reload");
  await expect(page.getByText("Please log in.")).toBeVisible();
});

test("a form on another website is refused", async ({ page }, info) => {
  await logIn(page, info);
  const target = new URL("/api/orders", info.project.metadata.ordersServer).href;
  await page.route("http://localhost:4179/", (route) => route.fulfill({
    contentType: "text/html",
    body: `<form method="post" enctype="text/plain" action="${target}"><input name="a" value="b"><button>Win</button></form>`,
  }));
  await page.goto("http://localhost:4179/");
  const answer = page.waitForResponse(target);
  await press(page, "Win");
  expect((await answer).status()).toBe(403);
});
