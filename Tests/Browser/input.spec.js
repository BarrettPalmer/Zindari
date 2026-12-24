import { expect, test } from "@playwright/test";
import { openFixture } from "./fixture-page.js";

test.beforeEach(({ page }, info) => openFixture(page, info));
test.afterEach(({ page }) => expect(page.failures).toEqual([]));

test("text in any script survives the way through Swift", async ({ page }) => {
  const samples = {
    "combining marks": "e\u0301 a\u0308\u0323",
    "joined emoji": "👩‍👩‍👧‍👦 🏳️‍🌈 👍🏽 🇨🇭",
    "right to left": "שלום עולם مرحبا",
    "Indic and Thai": "नमस्ते สวัสดี",
    "outside the basic plane": "𠮷野家 𝒵",
    "invisible characters": "a\u200Bb\u00A0c\u2060d",
  };
  for (const [script, text] of Object.entries(samples)) {
    await page.getByRole("textbox", { name: "Name" }).fill(text);
    const shown = await page.getByText(/^Hello, /).evaluate((element) => element.textContent);
    expect(shown, script).toBe(`Hello, ${text}!`);
  }
});

test("half of a surrogate pair becomes a replacement character", async ({ page }) => {
  await page.getByRole("textbox", { name: "Name" }).evaluate((field) => {
    field.value = "a\uD83Db";
    field.dispatchEvent(new InputEvent("input", { bubbles: true }));
  });
  await expect(page.getByText("Hello, a\uFFFDb!")).toBeVisible();
});

test("rejected text is corrected after the composition, not during it", async ({ page }) => {
  const field = page.getByRole("textbox", { name: "Digits" });
  await field.pressSequentially("1");
  const during = await field.evaluate((element) => {
    element.dispatchEvent(new CompositionEvent("compositionstart", { bubbles: true }));
    element.value = "1か";
    element.dispatchEvent(new InputEvent("input", { bubbles: true, isComposing: true }));
    return element.value;
  });
  expect(during).toBe("1か");
  await field.evaluate((element) => element.dispatchEvent(new CompositionEvent("compositionend", { bubbles: true })));
  await expect(field).toHaveValue("1");
  await field.pressSequentially("2");
  await expect(field).toHaveValue("12");
});
