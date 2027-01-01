import { fileURLToPath } from "node:url";
import { defineConfig, devices } from "@playwright/test";

// Address of a server of the Orders example that already runs, such as a container. Only the tests of the example then run.
// ORDERS_LOG then names a file with that server's output, because the tests read login codes there.
const running = process.env.ORDERS_SERVER;
const variants = running ? ["embedded"] : ["embedded", "full"];
// Each variant of the Orders example has a server of its own.
const ordersPorts = { embedded: 4175, full: 4176 };
// A second server of each variant refuses a client after one code, for the test of that limit.
const limitedPorts = { embedded: 4181, full: 4182 };
const orders = "../../Examples/Orders/dist";
const logOf = (variant) => fileURLToPath(new URL(`${orders}/OrdersServer-${variant}.log`, import.meta.url));
const browsers = {
  chrome: { ...devices["Desktop Chrome"], channel: "chrome" },
  firefox: devices["Desktop Firefox"],
  webkit: devices["Desktop Safari"],
};

// Every test of a project logs in from the same address, so the usual limits are too low here.
const ordersServer = (variant, port, log, codesPerHour) => ({
  command: `exec ${orders}/OrdersServer > "$ORDERS_LOG"`,
  env: {
    WEB_FILES: `${orders}/OrdersClient-${variant}`, PORT: `${port}`, ALLOW_HTTP: "true", EMAIL_DELIVERY: "log",
    LOGIN_CODES_PER_HOUR: codesPerHour, LOGIN_ATTEMPTS_PER_HOUR: "1000", ORDERS_LOG: log,
  },
  port,
});

export default defineConfig({
  testMatch: running ? ["orders.spec.js", "sessions.spec.js", "hydration.spec.js"] : "*.spec.js",
  fullyParallel: true,
  workers: 4,
  timeout: 20_000,
  reporter: "list",
  use: { baseURL: "http://127.0.0.1:4173" },
  webServer: running ? [] : [
    { command: "node server.js", port: 4173 },
    ...variants.flatMap((variant) => [
      ordersServer(variant, ordersPorts[variant], logOf(variant), "1000"),
      ordersServer(variant, limitedPorts[variant], logOf(`limited-${variant}`), "1"),
    ]),
  ],
  projects: Object.entries(browsers).flatMap(([browser, use]) =>
    variants.map((variant) => ({
      name: `${browser}-${variant}`,
      use,
      metadata: {
        variant, ordersServer: running ?? `http://127.0.0.1:${ordersPorts[variant]}/`,
        ordersLog: running ? process.env.ORDERS_LOG : logOf(variant),
        limitedServer: `http://127.0.0.1:${limitedPorts[variant]}/`,
      },
      testIgnore: browser === "chrome" ? [] : ["chrome-only.spec.js"],
    }))),
});
