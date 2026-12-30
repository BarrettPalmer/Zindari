import { fileURLToPath } from "node:url";
import { defineConfig, devices } from "@playwright/test";

// Address of a server of the Orders example that already runs, such as a container. Only the tests of the example then run.
// ORDERS_LOG then names a file with that server's output, because the tests read login codes there.
const running = process.env.ORDERS_SERVER;
const variants = running ? ["embedded"] : ["embedded", "full"];
// Each variant of the Orders example has a server of its own.
const ordersPorts = { embedded: 4175, full: 4176 };
const orders = "../../Examples/Orders/dist";
const logOf = (variant) => fileURLToPath(new URL(`${orders}/OrdersServer-${variant}.log`, import.meta.url));
const browsers = {
  chrome: { ...devices["Desktop Chrome"], channel: "chrome" },
  firefox: devices["Desktop Firefox"],
  webkit: devices["Desktop Safari"],
};

export default defineConfig({
  testMatch: running ? ["orders.spec.js", "sessions.spec.js", "hydration.spec.js"] : "*.spec.js",
  fullyParallel: true,
  workers: 4,
  timeout: 20_000,
  reporter: "list",
  use: { baseURL: "http://127.0.0.1:4173" },
  webServer: running ? [] : [
    { command: "node server.js", port: 4173 },
    ...variants.map((variant) => ({
      command: `exec ${orders}/OrdersServer > "$ORDERS_LOG"`,
      env: {
        WEB_FILES: `${orders}/OrdersClient-${variant}`, PORT: `${ordersPorts[variant]}`, ALLOW_HTTP: "true",
        EMAIL_DELIVERY: "log", ORDERS_LOG: logOf(variant),
      },
      port: ordersPorts[variant],
    })),
  ],
  projects: Object.entries(browsers).flatMap(([browser, use]) =>
    variants.map((variant) => ({
      name: `${browser}-${variant}`,
      use,
      metadata: {
        variant, ordersServer: running ?? `http://127.0.0.1:${ordersPorts[variant]}/`,
        ordersLog: running ? process.env.ORDERS_LOG : logOf(variant),
      },
      testIgnore: browser === "chrome" ? [] : ["chrome-only.spec.js"],
    }))),
});
