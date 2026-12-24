import { expect, test } from "@playwright/test";

test.beforeEach(async ({ page }, info) => {
  const problems = [];
  page.on("pageerror", (error) => problems.push(error.message));
  page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
  page.problems = problems;
  await page.goto(`/Examples/Tasks/dist/Tasks-${info.project.metadata.variant}/index.html`);
  await expect(page.getByRole("heading", { name: "Tasks" })).toBeVisible();
});

test.afterEach(({ page }) => expect(page.problems).toEqual([]));

const stats = (page) => page.evaluate(() => ({ ...globalThis.zindari.stats }));

// Records every DOM change, independently of the runtime's own counters.
const observeMutations = (page) => page.evaluate(() => {
  globalThis.changed = [];
  new MutationObserver((records) => {
    for (const record of records) globalThis.changed.push(record.target.textContent);
  }).observe(document.querySelector("main"), { childList: true, characterData: true, subtree: true });
});

test("renders the initial state in one commit", async ({ page }) => {
  await expect(page.getByText("3 of 3 remaining")).toBeVisible();
  expect((await stats(page)).commits).toBe(1);
});

test("an event updates signals and computed values", async ({ page }) => {
  await page.getByRole("button", { name: "Complete" }).first().click();
  await expect(page.getByText("2 of 3 remaining")).toBeVisible();
  await page.getByRole("button", { name: "Reopen" }).click();
  await expect(page.getByText("3 of 3 remaining")).toBeVisible();
});

test("only dependent nodes change", async ({ page }) => {
  await observeMutations(page);
  const before = await stats(page);
  await page.getByRole("button", { name: "Count" }).click();
  await expect(page.getByText("Unrelated counter: 1")).toBeVisible();
  expect(await page.evaluate(() => globalThis.changed)).toEqual(["Unrelated counter: 1"]);

  await page.getByRole("button", { name: "Complete" }).nth(1).click();
  await expect(page.getByText("2 of 3 remaining")).toBeVisible();
  expect((await page.evaluate(() => globalThis.changed)).slice(1).sort()).toEqual(["2 of 3 remaining", "Reopen"]);

  const after = await stats(page);
  expect(after.dispatches - before.dispatches).toBe(2);
  expect(after.commits - before.commits).toBe(2);
  expect(after.mutations - before.mutations).toBe(3);
});

test("text is never interpreted as markup", async ({ page }) => {
  await expect(page.getByText("<b>Escape</b> & display 🎉", { exact: true })).toBeVisible();
  expect(await page.locator("main b").count()).toBe(0);
});

test("buttons work from the keyboard", async ({ page }) => {
  await page.getByRole("button", { name: "Count" }).focus();
  await page.keyboard.press("Enter");
  await expect(page.getByText("Unrelated counter: 1")).toBeVisible();
});

test("tasks can be added and deleted without touching other rows", async ({ page }) => {
  const field = page.getByRole("textbox", { name: "New task" });
  await field.fill("Buy <milk>");
  await observeMutations(page);
  await page.getByRole("button", { name: "Add" }).click();
  await expect(page.getByText("Buy <milk>", { exact: true })).toBeVisible();
  await expect(page.getByText("4 of 4 remaining")).toBeVisible();
  await expect(field).toHaveValue("");
  expect((await page.evaluate(() => globalThis.changed)).filter((text) => text.includes("engine")).length).toBeLessThanOrEqual(1);

  for (let count = 4; count > 0; count -= 1) await page.getByRole("button", { name: "Delete" }).first().click();
  await expect(page.getByText("Nothing to do")).toBeVisible();
  await expect(page.getByText("0 of 0 remaining")).toBeVisible();
});
