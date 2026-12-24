// Tests that need Chrome's debugging protocol, which can simulate an input method and count the nodes in memory.
import { expect, test } from "@playwright/test";
import { openFixture, press, pressRepeatedly } from "./fixture-page.js";

test.beforeEach(({ page }, info) => openFixture(page, info));
test.afterEach(({ page }) => expect(page.failures).toEqual([]));

test("an input method can compose text", async ({ page }) => {
  const session = await page.context().newCDPSession(page);
  const compose = (text) =>
    session.send("Input.imeSetComposition", { text, selectionStart: text.length, selectionEnd: text.length });
  const field = page.getByRole("textbox", { name: "Name" });
  await press(page, "Clear name");
  await field.focus();
  for (const text of ["k", "か", "かn", "かん", "かんj", "かんじ"]) {
    await compose(text);
    await expect(field).toHaveValue(text);
    await expect(page.getByText(`Hello, ${text}!`)).toBeVisible();
  }
  await session.send("Input.insertText", { text: "漢字" });
  await expect(field).toHaveValue("漢字");
  await expect(page.getByText("Hello, 漢字!")).toBeVisible();
});

test("an input method can compose in a field that rejects the text", async ({ page }) => {
  const session = await page.context().newCDPSession(page);
  const field = page.getByRole("textbox", { name: "Digits" });
  await field.pressSequentially("7");
  await session.send("Input.imeSetComposition", { text: "か", selectionStart: 1, selectionEnd: 1 });
  await expect(field).toHaveValue("7か");
  await session.send("Input.insertText", { text: "8課" });
  await expect(field).toHaveValue("78");
});

test("removed elements can be collected by the browser", async ({ page }) => {
  const session = await page.context().newCDPSession(page);
  const count = async () => {
    await session.send("HeapProfiler.collectGarbage");
    const { nodes, jsEventListeners } = await session.send("Memory.getDOMCounters");
    return { nodes, jsEventListeners };
  };
  await pressRepeatedly(page, "Toggle list", 20);
  const before = await count();
  await pressRepeatedly(page, "Toggle list", 1000);
  const after = await count();
  expect(after.jsEventListeners).toBe(before.jsEventListeners);
  expect(after.nodes - before.nodes).toBeLessThan(20);
});
