// Logging in, and what one user or another website can do with somebody else's session.
import { expect, test } from "@playwright/test";
import { ask, logIn, userOf } from "./orders-page.js";

const press = (page, name) => page.getByRole("button", { name, exact: true }).click();

test("logging in and out", async ({ page }, info) => {
  const failures = [];
  page.on("pageerror", (error) => failures.push(error.message));
  await page.goto(info.project.metadata.ordersServer);
  // Pressed at once, possibly before the application runs.
  await page.getByLabel("Your name").fill(userOf(info));
  await press(page, "Log in");
  await expect(page.getByRole("heading", { name: "Orders" })).toBeVisible();
  await expect(page.getByText(userOf(info))).toBeVisible();
  expect(await page.evaluate(() => document.cookie)).toBe("");

  await page.reload();
  await expect(page.getByRole("heading", { name: "Orders" })).toBeVisible();
  await press(page, "Log out");
  await expect(page.getByRole("heading", { name: "Log in" })).toBeVisible();
  await page.reload();
  await expect(page.getByRole("heading", { name: "Log in" })).toBeVisible();
  expect(failures).toEqual([]);
});

test("a name is checked by the server", async ({ page }, info) => {
  await page.goto(info.project.metadata.ordersServer);
  await press(page, "Log in");
  await expect(page.getByText("A name needs 1 to 50 characters.")).toBeVisible();
});

test("nobody reaches the orders of somebody else", async ({ page, browser }, info) => {
  await logIn(page, info);
  const { id } = await (await ask(page, info, "POST", "/api/orders", { title: "Private" })).json();
  const context = await browser.newContext();
  const stranger = await context.newPage();
  const paths = [["GET", "/api/orders"], ["GET", `/api/orders/${id}`], ["DELETE", `/api/orders/${id}`]];
  for (const [method, path] of paths) expect((await ask(stranger, info, method, path)).status()).toBe(401);
  await logIn(stranger, info, `Stranger ${userOf(info)}`.slice(0, 50));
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
