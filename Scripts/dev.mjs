// Development server: builds an application, shows it, and builds and reloads it again after each change.
// Usage: node Scripts/dev.mjs <package-directory> <browser executable> [server executable]
// PORT chooses the port of the page, 3000 by default. A server executable gets HOST, PORT, WEB_FILES and ALLOW_HTTP.
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { startDevelopment } from "./development/development.mjs";
import { ServerProcess, explain, run } from "./development/processes.mjs";
import { watchSources } from "./development/watcher.mjs";

const [folder, client, server] = process.argv.slice(2);
if (!folder || !client) {
  console.error("Usage: node Scripts/dev.mjs <package-directory> <browser executable> [server executable]");
  process.exit(64);
}
const root = fileURLToPath(new URL("..", import.meta.url));
const directory = resolve(folder);
const port = Number(process.env.PORT ?? 3000);
const site = join(directory, "dist", `${client}-embedded`);
const application = server && new ServerProcess({ port: port + 1, site });

async function build() {
  // Both read the same sources, but each has a build folder of its own.
  const web = run("Scripts/build-web.sh", [directory, client, "embedded"], root);
  const native = server
    ? run("bash", ["-c", 'source Scripts/toolchain.sh && swift build --package-path "$1" --product "$2" && '
      + 'swift build --package-path "$1" --show-bin-path', "build", directory, server], root)
    : undefined;
  // Waits for both, so that no build is still running when the next one starts.
  const results = await Promise.allSettled([web, native]);
  const failures = results.filter((result) => result.status === "rejected").map((result) => result.reason.message);
  if (failures.length > 0) throw new Error(explain(failures.join("\n")));
  if (server) await application.restart(join(results[1].value.trim().split("\n").at(-1), server));
}

const development = await startDevelopment({ port, build, site, target: application && port + 1 });
const watcher = watchSources([directory, ...["Sources", "Runtime", "Adapters"].map((name) => join(root, name))], () => development.rebuild());
console.log(`Building. Then open ${development.address}`);
await development.rebuild();

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.once(signal, async () => {
    watcher.close();
    await application?.stop();
    await development.close();
    process.exit(0);
  });
}
