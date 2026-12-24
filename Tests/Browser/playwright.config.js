import { defineConfig, devices } from "@playwright/test";

const variants = ["embedded", "full"];
const browsers = {
  chrome: { ...devices["Desktop Chrome"], channel: "chrome" },
  firefox: devices["Desktop Firefox"],
  webkit: devices["Desktop Safari"],
};

export default defineConfig({
  testMatch: "*.spec.js",
  fullyParallel: true,
  workers: 4,
  timeout: 20_000,
  reporter: "list",
  use: { baseURL: "http://127.0.0.1:4173" },
  webServer: { command: "node server.js", port: 4173 },
  projects: Object.entries(browsers).flatMap(([browser, use]) =>
    variants.map((variant) => ({
      name: `${browser}-${variant}`,
      use,
      metadata: { variant },
      testIgnore: browser === "chrome" ? [] : ["chrome-only.spec.js"],
    }))),
});
