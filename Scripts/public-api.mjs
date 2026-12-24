// Compares the public API with the approved record in docs/api, so that no change is silent.
// Usage: node Scripts/public-api.mjs [--update]
// Reads the compiler's own symbol graphs. API that exists only when compiling for WebAssembly is not covered.
import { execFileSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const record = join(root, "docs/api");
const scratch = join(root, ".build/public-api");
const update = process.argv.includes("--update");

const modules = readdirSync(join(root, "Sources"), { withFileTypes: true })
  .filter((entry) => entry.isDirectory())
  .map((entry) => entry.name)
  .filter((name) => readdirSync(join(root, "Sources", name)).some((file) => file.endsWith(".swift")));

// An incremental build writes graphs only for modules it recompiles. If one is missing, start from nothing.
if (!modules.every((module) => existsSync(join(scratch, "graphs", `${module}.symbols.json`)))) {
  rmSync(scratch, { recursive: true, force: true });
}
mkdirSync(join(scratch, "graphs"), { recursive: true });
execFileSync("swift", [
  "build", "--package-path", root, "--scratch-path", scratch,
  "-Xswiftc", "-emit-symbol-graph", "-Xswiftc", "-emit-symbol-graph-dir", "-Xswiftc", join(scratch, "graphs"),
  "-Xswiftc", "-symbol-graph-minimum-access-level", "-Xswiftc", "public",
], { stdio: ["ignore", "ignore", "inherit"] });

function describe(module) {
  const graph = JSON.parse(readFileSync(join(scratch, "graphs", `${module}.symbols.json`), "utf8"));
  return graph.symbols
    .filter((symbol) => !symbol.identifier.precise.includes("::SYNTHESIZED::"))
    .map((symbol) => {
      const declaration = symbol.declarationFragments.map((part) => part.spelling).join("").replace(/\s+/g, " ");
      return `${symbol.pathComponents.join(".")}  |  ${declaration}`;
    })
    .sort()
    .join("\n") + "\n";
}

let failed = false;
mkdirSync(record, { recursive: true });
for (const module of modules) {
  const path = join(record, `${module}.txt`);
  const actual = describe(module);
  if (update) {
    writeFileSync(path, actual);
    continue;
  }
  const approved = existsSync(path) ? readFileSync(path, "utf8") : "";
  if (approved === actual) continue;
  failed = true;
  const before = new Set(approved.split("\n"));
  const after = new Set(actual.split("\n"));
  for (const line of before) if (line && !after.has(line)) console.error(`error: ${module} removed: ${line}`);
  for (const line of after) if (line && !before.has(line)) console.error(`error: ${module} added:   ${line}`);
}
if (failed) {
  console.error("If this change is intended, run 'node Scripts/public-api.mjs --update', describe it in PUBLIC_API.md and mention it in your report.");
  process.exit(1);
}
console.log(update ? "Recorded the public API in docs/api." : "Public API checks passed.");
