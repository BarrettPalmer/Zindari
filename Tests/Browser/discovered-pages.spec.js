// Pages that the build found in the folder Pages of the fixture.
import { expect, test } from "@playwright/test";
import { openFixture, press } from "./fixture-page.js";

const follow = (page, name) => page.getByRole("link", { name, exact: true }).click();
const heading = (page) => page.getByRole("heading", { level: 1 });

test("a fixed address wins over a page that also accepts it", async ({ page }, info) => {
  await openFixture(page, info);
  await follow(page, "Recent orders");
  await expect(heading(page)).toHaveText("Recent orders");
  await follow(page, "Order 7");
  await expect(heading(page)).toHaveText("Order 7");
  expect(page.failures).toEqual([]);
});

test("a page gets each value of its address", async ({ page }, info) => {
  await openFixture(page, info);
  await follow(page, "Line 2");
  await expect(heading(page)).toHaveText("Line 2 of order 7");
});

test("pages share what the application gives them", async ({ page }, info) => {
  await openFixture(page, info);
  await follow(page, "Order 7");
  await press(page, "Make favourite");
  await follow(page, "Start");
  await expect(page.getByText("Favourite order: 7")).toBeVisible();
});
