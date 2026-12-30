import { expect, test } from "@playwright/test";
import { openFixture, press, pressRepeatedly, resources } from "./fixture-page.js";

test.beforeEach(({ page }, info) => openFixture(page, info));
test.afterEach(({ page }) => expect(page.failures).toEqual([]));

test("mounting and removing content repeatedly releases nodes, listeners and memory", async ({ page }) => {
  await pressRepeatedly(page, "Toggle list", 200);
  const warm = await resources(page);
  await pressRepeatedly(page, "Toggle list", 2000);
  expect(await resources(page)).toEqual(warm);
});

test("a long-running page keeps its memory constant", async ({ page }) => {
  await pressRepeatedly(page, "Count", 1000);
  await pressRepeatedly(page, "Reverse", 1000);
  const warm = await resources(page);
  await pressRepeatedly(page, "Count", 20_000);
  await pressRepeatedly(page, "Reverse", 5000);
  await expect(page.getByText("Crash count: 21000")).toBeVisible();
  expect(await resources(page)).toEqual(warm);
});

test("large reactive graphs update correctly and are released", async ({ page }) => {
  const graphs = { "Build a wide graph": "wide 60000", "Build a deep graph": "deep 499 500" };
  for (const [button, result] of Object.entries(graphs)) {
    await press(page, button);
    await expect(page.getByText(`Graph result: ${result}`)).toBeVisible();
    // The allocator needs several runs until it uses its memory again in the same way.
    await pressRepeatedly(page, button, 9);
    const warm = await resources(page);
    await pressRepeatedly(page, button, 5);
    expect(await resources(page)).toEqual(warm);
  }
});
