// Links, pages and browser history.
import { expect, test } from "@playwright/test";
import { openFixture, press, site } from "./fixture-page.js";

const follow = (page, name, options) => page.getByRole("link", { name, exact: true }).click(options);
const heading = (page) => page.getByRole("heading", { level: 1 });
const path = (page) => new URL(page.url()).pathname;

// Does what a server does for an application with pages: answers every address with the same document.
async function openAt(page, info, address) {
  page.failures = [];
  page.on("pageerror", (error) => page.failures.push(error.message));
  await page.route((url) => !url.pathname.includes("/dist/"), async (route) => {
    const response = await route.fetch({ url: `http://127.0.0.1:4173${site(info)}/index.html` });
    const body = (await response.text()).replaceAll('"./', `"${site(info)}/`);
    await route.fulfill({ response, body });
  });
  await page.goto(address);
  await page.waitForFunction(() => globalThis.zindari !== undefined);
}

test("a link shows its page without loading a document", async ({ page }, info) => {
  await openFixture(page, info);
  await expect(page.getByText("No page has this address")).toBeVisible();
  await press(page, "Count");
  await follow(page, "Order 7");
  await expect(heading(page)).toHaveText("Order 7");
  expect(path(page)).toBe("/orders/7");
  await expect(page.getByText("Crash count: 1")).toBeVisible();
  await expect(page.getByText("No page has this address")).toHaveCount(0);
  expect(page.failures).toEqual([]);
});

test("back and forward show earlier pages", async ({ page }, info) => {
  await openFixture(page, info);
  await follow(page, "Start");
  await follow(page, "Order 7");
  await page.goBack();
  await expect(heading(page)).toHaveText("Start page");
  await page.goForward();
  await expect(heading(page)).toHaveText("Order 7");
  await page.goBack();
  await page.goBack();
  await expect(page.getByText("No page has this address")).toBeVisible();
});

test("the current link keeps the page and adds no history", async ({ page }, info) => {
  await openFixture(page, info);
  await follow(page, "Order 7");
  await press(page, "Order count: 1");
  const length = await page.evaluate(() => history.length);
  await follow(page, "Order 7");
  await expect(page.getByRole("button", { name: "Order count: 2" })).toBeVisible();
  expect(await page.evaluate(() => history.length)).toBe(length);
});

test("an address can be opened directly", async ({ page }, info) => {
  await openAt(page, info, "/orders/7");
  await expect(heading(page)).toHaveText("Order 7");
  await page.reload();
  await expect(heading(page)).toHaveText("Order 7");
  expect(page.failures).toEqual([]);
});

test("unusual text in an address stays one segment, also after a reload", async ({ page }, info) => {
  await openAt(page, info, "/start");
  await follow(page, "Unusual order");
  await expect(heading(page)).toHaveText("Order ../a?b#é//%2F");
  expect(path(page).split("/")).toHaveLength(3);
  await page.reload();
  await expect(heading(page)).toHaveText("Order ../a?b#é//%2F");
});

test("the focus moves to the new page's heading", async ({ page }, info) => {
  await openFixture(page, info);
  await page.getByRole("link", { name: "Order 7" }).focus();
  await page.keyboard.press("Enter");
  await expect(heading(page)).toBeFocused();
  expect(await page.evaluate(() => scrollY)).toBe(0);
});

test("a click with a modifier key stays with the browser", async ({ page }, info) => {
  await openFixture(page, info);
  const before = page.url();
  // Shows that the runtime did not take the click, and keeps the browser from opening a window.
  await page.evaluate(() => addEventListener("click", (event) => {
    globalThis.wasTaken = event.defaultPrevented;
    event.preventDefault();
  }));
  await follow(page, "Order 7", { modifiers: ["Shift"] });
  expect(await page.evaluate(() => globalThis.wasTaken)).toBe(false);
  expect(page.url()).toBe(before);
  await expect(page.getByText("No page has this address")).toBeVisible();
});

test("a page that crashes is reported", async ({ page }, info) => {
  await openAt(page, info, "/start");
  await follow(page, "Crashing page");
  await expect(page.getByRole("alert")).toContainText("This page stopped working");
  expect(page.failures).toHaveLength(1);
  expect(page.failures[0]).toContain("while showing a page");
  expect(path(page)).toBe("/start");
});
