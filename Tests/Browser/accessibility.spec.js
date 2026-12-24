// Checks what browsers tell assistive technology. It does not replace listening to a screen reader.
import { expect, test } from "@playwright/test";
import { openFixture, press } from "./fixture-page.js";

test.beforeEach(({ page }, info) => openFixture(page, info));

test("controls have roles and names", async ({ page }) => {
  await expect(page.locator("[data-zindari-app]")).toMatchAriaSnapshot(`
    - paragraph: "Crash count: 0"
    - button "Count"
    - button "Toggle list"
    - textbox "Note 1"
    - textbox "Note 4"
    - textbox "Name"
  `);
});

test("the page works with the keyboard alone", async ({ page }) => {
  const count = page.getByRole("button", { name: "Count", exact: true });
  await count.focus();
  await page.keyboard.press("Enter");
  await page.keyboard.press("Space");
  await expect(page.getByText("Crash count: 2")).toBeVisible();
  await page.getByRole("textbox", { name: "Note 1" }).focus();
  await page.keyboard.press("Tab");
  await expect(page.getByRole("textbox", { name: "Note 2" })).toBeFocused();
});

test("focus order follows the visible order after rows move", async ({ page }) => {
  await press(page, "Reverse");
  await page.getByRole("textbox", { name: "Note 4" }).focus();
  await page.keyboard.press("Tab");
  await expect(page.getByRole("textbox", { name: "Note 3" })).toBeFocused();
});

test("a crash is announced and removes the stopped controls", async ({ page }) => {
  await press(page, "Read past the end");
  await expect(page.getByRole("alert")).toBeVisible();
  const focused = await page.getByRole("button", { name: "Count", exact: true }).evaluate((button) => {
    button.focus();
    return button === document.activeElement;
  });
  expect(focused).toBe(false);
  await page.getByRole("button", { name: "Reload" }).focus();
  await expect(page.getByRole("button", { name: "Reload" })).toBeFocused();
});
