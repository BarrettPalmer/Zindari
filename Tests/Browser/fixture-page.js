// Shared by the tests of the fixture application.
import { expect } from "@playwright/test";

export const site = (info) => `/Tests/Browser/Fixture/dist/Fixture-${info.project.metadata.variant}`;

export async function openFixture(page, info) {
  page.failures = [];
  page.on("pageerror", (error) => page.failures.push(error.message));
  await page.goto(`${site(info)}/index.html`);
  await expect(page.getByText("Crash count: 0")).toBeVisible();
}

export const press = (page, name) => page.getByRole("button", { name, exact: true }).click();

// Presses inside the page, which is fast enough for thousands of repetitions.
export const pressRepeatedly = (page, name, times) =>
  page.getByRole("button", { name, exact: true }).evaluate((button, count) => {
    for (let index = 0; index < count; index += 1) button.click();
  }, times);

export const resources = (page) => page.evaluate(() => globalThis.zindari.resources());
