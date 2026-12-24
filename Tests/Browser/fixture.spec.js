import { expect, test } from "@playwright/test";
import { openFixture, press, resources, site } from "./fixture-page.js";

test.beforeEach(({ page }, info) => openFixture(page, info));

const labels = (page) => page.getByRole("textbox", { name: /^Note/ })
  .evaluateAll((fields) => fields.map((field) => field.getAttribute("aria-label")));

test.describe("crashes", () => {
  const crash = async (page, name) => {
    await press(page, name);
    await expect(page.getByRole("alert")).toContainText("This page stopped working");
    await expect.poll(() => page.failures.length).toBe(1);
    return page.failures[0];
  };

  test("a framework error explains itself", async ({ page }) => {
    const message = await crash(page, "Write in a computed value");
    expect(message).toBe("Zindari: the application stopped while handling a press: a computed value must not write to a signal");
  });

  test("a run-time check is described without inventing a cause", async ({ page }) => {
    expect(await crash(page, "Read past the end")).toContain("Swift stopped at a run-time check, such as");
  });

  test("the message of fatalError is shown when the build contains it", async ({ page }, info) => {
    const message = await crash(page, "Stop with fatalError");
    const isFull = info.project.metadata.variant === "full";
    expect(message).toContain(isFull ? "a message from the application" : "This build contains no message for it");
  });

  test("a stopped application ignores events and shows no detail to the user", async ({ page }) => {
    const message = await crash(page, "Write in a computed value");
    await page.getByText("Count", { exact: true }).evaluate((button) => button.click());
    await expect(page.getByText("Crash count: 0")).toBeVisible();
    expect(page.failures).toEqual([message]);
    await expect(page.getByRole("alert")).not.toContainText("computed");
    await page.getByRole("button", { name: "Reload" }).click();
    await expect(page.getByRole("alert")).toHaveCount(0);
    await press(page, "Count");
    await expect(page.getByText("Crash count: 1")).toBeVisible();
  });

  test("a missing application file is reported", async ({ page }, info) => {
    await page.route("**/app.wasm", (route) => route.fulfill({ status: 404 }));
    await page.goto(`${site(info)}/index.html`);
    await expect(page.getByRole("alert")).toBeVisible();
    await expect.poll(() => page.failures.join()).toContain("stopped while loading");
    expect(page.failures.join()).toContain("status 404");
  });
});

test.describe("lists and conditions", () => {
  test.afterEach(({ page }) => expect(page.failures).toEqual([]));

  test("moved rows keep their elements, text and focus", async ({ page }) => {
    const second = page.getByRole("textbox", { name: "Note 2" });
    await second.fill("kept");
    await second.evaluate((field) => { globalThis.original = field; });
    await page.getByRole("button", { name: "Reverse" }).evaluate((button) => {
      globalThis.original.focus();
      button.click();
    });
    expect(await labels(page)).toEqual(["Note 4", "Note 3", "Note 2", "Note 1"]);
    await expect(second).toHaveValue("kept");
    await expect(second).toBeFocused();
    expect(await second.evaluate((field) => field === globalThis.original)).toBe(true);
  });

  test("moving one row changes one element", async ({ page }) => {
    const mutations = () => page.evaluate(() => globalThis.zindari.stats.mutations);
    const before = await mutations();
    await press(page, "Move last to front");
    expect(await labels(page)).toEqual(["Note 4", "Note 1", "Note 2", "Note 3"]);
    expect(await mutations() - before).toBe(1);
  });

  test("removed content releases its nodes and starts fresh", async ({ page }) => {
    await page.getByRole("textbox", { name: "Note 1" }).fill("gone");
    const shown = (await resources(page)).nodes;
    await press(page, "Toggle list");
    await expect(page.getByText("The list is hidden")).toBeVisible();
    expect(await labels(page)).toEqual([]);
    for (let round = 0; round < 5; round += 1) await press(page, "Toggle list");
    await expect(page.getByRole("textbox", { name: "Note 1" })).toHaveValue("");
    expect((await resources(page)).nodes).toBe(shown);
    await press(page, "Remove first");
    expect(await labels(page)).toEqual(["Note 2", "Note 3", "Note 4"]);
  });
});

test.describe("text input", () => {
  test.afterEach(({ page }) => expect(page.failures).toEqual([]));

  test("typing updates readers and keeps the cursor in place", async ({ page }) => {
    const field = page.getByRole("textbox", { name: "Name" });
    await field.focus();
    await field.evaluate((element) => element.setSelectionRange(1, 1));
    await page.keyboard.type("é🎉");
    await expect(field).toHaveValue("Aé🎉da");
    await expect(page.getByText("Hello, Aé🎉da!")).toBeVisible();
    await press(page, "Clear name");
    await expect(field).toHaveValue("");
    await expect(page.getByText("Hello, !")).toBeVisible();
  });

  test("text that the application rejects disappears from the field", async ({ page }) => {
    const field = page.getByRole("textbox", { name: "Digits" });
    await field.pressSequentially("1a2b3");
    await expect(field).toHaveValue("123");
  });

  test("long text arrives complete", async ({ page }) => {
    const text = "ä".repeat(200_000);
    await page.getByRole("textbox", { name: "Name" }).fill(text);
    await expect(page.getByText(`Hello, ${text}!`)).toBeAttached();
  });
});

test("models are read and written, and bad input is an error", async ({ page }) => {
  const source = page.getByRole("textbox", { name: "JSON" });
  const cases = [
    ['{ "tags": ["a", "\\ud83c\\udf89"], "id": -7, "text": "é\\"\\n", "weight": 1.5, "new": {} }', '{"id":-7,"text":"é\\"\\n","weight":1.5,"tags":["a","🎉"]}'],
    ['{"id":1,"text":"","tags":[]}', '{"id":1,"text":"","tags":[]}'],
    ['{"id":3000000000,"text":"","tags":[]}', "wrong type for id"],
    ['{"id":1,"text":""}', "missing tags"],
    ['{"id":1,}', "invalid at 8"],
    ["[".repeat(100_000), "deeper than 128"],
  ];
  for (const [input, output] of cases) {
    await source.fill(input);
    await expect(page.getByText(`Model: ${output}`, { exact: true })).toBeVisible();
  }
  expect(page.failures).toEqual([]);
});
