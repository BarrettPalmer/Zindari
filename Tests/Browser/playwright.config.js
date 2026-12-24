import { defineConfig, devices } from "@playwright/test";

const variants = ["embedded", "full"];
// Each variant of the Orders example has a server of its own.
const ordersPorts = { embedded: 4175, full: 4176 };
const orders = "../../Examples/Orders/dist";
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
  webServer: [
    { command: "node server.js", port: 4173 },
    ...variants.map((variant) => ({
      command: `${orders}/OrdersServer ${orders}/OrdersClient-${variant} ${ordersPorts[variant]}`,
      port: ordersPorts[variant],
    })),
  ],
  projects: Object.entries(browsers).flatMap(([browser, use]) =>
    variants.map((variant) => ({
      name: `${browser}-${variant}`,
      use,
      metadata: { variant, ordersServer: `http://127.0.0.1:${ordersPorts[variant]}/` },
      testIgnore: browser === "chrome" ? [] : ["chrome-only.spec.js"],
    }))),
});
