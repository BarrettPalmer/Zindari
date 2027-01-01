// The limit on requests of one client. It needs a server with a low limit, which only the configuration of these tests starts.
import { expect, test } from "@playwright/test";
import { userOf } from "./orders-page.js";

test("too many requests for codes are refused with an explanation", async ({ page }, info) => {
  const server = info.project.metadata.limitedServer;
  const failures = [];
  page.on("pageerror", (error) => failures.push(error.message));
  const ask = () => page.request.post(new URL("/api/login-codes", server).href, {
    data: { address: userOf(info) }, headers: { origin: new URL(server).origin },
  });
  // The browsers share this server and its one allowance, so another one may have used it already.
  await ask();
  const refused = await ask();
  expect(refused.status()).toBe(429);
  expect(Number(refused.headers()["retry-after"])).toBeGreaterThan(0);
  await page.goto(server);
  await page.getByLabel("Email address").fill(userOf(info));
  await page.getByRole("button", { name: "Send code", exact: true }).click();
  await expect(page.getByText("Too many requests. Please try again later.")).toBeVisible();
  await expect(page.getByLabel("Code")).toHaveCount(0);
  expect(failures).toEqual([]);
});
