// The errors that an endpoint declares. Playwright plays the server.
import { expect, test } from "@playwright/test";
import { openFixture, press } from "./fixture-page.js";

const declared = "application/vnd.zindari.failure+json";
const problem = '{"field":"title","reason":"é is taken"}';

test.beforeEach(({ page }, info) => openFixture(page, info));
test.afterEach(({ page }) => expect(page.failures).toEqual([]));

async function save(page, status, contentType, body) {
  await page.unroute("**/api/fixture/notes");
  await page.route("**/api/fixture/notes", (route) => route.fulfill({ status, contentType, body }));
  await press(page, "Save note");
}

const shows = (page, text) => expect(page.getByText(`Save: ${text}`, { exact: true })).toBeVisible();

test("a declared error arrives as a value with its status", async ({ page }) => {
  await save(page, 422, declared, problem);
  await shows(page, "problem 422 title: é is taken");
  await save(page, 200, "application/json", '"note"');
  await shows(page, "saved note");
  await save(page, 409, `${declared}; charset=utf-8`, problem);
  await shows(page, "problem 409 title: é is taken");
});

test("content that the server did not mark is not read as a declared error", async ({ page }) => {
  await save(page, 422, "application/json", problem);
  await shows(page, "refused 422 []");
  await save(page, 502, "text/html", "<h1>Bad gateway</h1>");
  await shows(page, "refused 502 []");
  await save(page, 429, "text/plain", problem);
  await shows(page, `refused 429 [${problem}]`);
});

test("marked content that does not fit is unreadable and stops nothing", async ({ page }) => {
  for (const body of ["", "<html>", "{", '{"field":1}', "[".repeat(100_000)]) {
    await save(page, 200, "application/json", '"note"');
    await shows(page, "saved note");
    await save(page, 422, declared, body);
    await shows(page, "unreadable");
  }
  // A success is never a declared error.
  await save(page, 200, declared, problem);
  await shows(page, "unreadable");
  await press(page, "Count");
  await expect(page.getByText("Crash count: 1")).toBeVisible();
});
