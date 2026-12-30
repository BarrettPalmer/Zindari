// Creates a new Zindari application outside this repository, from the files in `starter`.
// Usage: node Scripts/create.mjs <folder> [--server]
import { mkdirSync, readFileSync, readdirSync, realpathSync, statSync, writeFileSync } from "node:fs";
import { basename, dirname, join, resolve, sep } from "node:path";
import { fileURLToPath } from "node:url";

const root = realpathSync.native(fileURLToPath(new URL("..", import.meta.url)));
const templates = join(root, "Scripts", "starter");

// Each file of a new application, and the template it comes from. `Starter` in both stands for the application's name.
const shared = { ".gitignore": "common/gitignore", "README.md": "README.md", "Package.swift": "Package.swift" };
const forms = {
  browser: {
    ...shared,
    "Sources/Starter/Main.swift": "Main.swift",
    "Sources/Starter/Counter.swift": "common/Counter.swift",
    "Tests/StarterTests/CounterTests.swift": "CounterTests.swift",
  },
  server: {
    ...shared,
    // The versions that the adapter is tested with.
    "Package.resolved": "../../Adapters/ZindariHummingbird/Package.resolved",
    "Sources/StarterShared/StartPage.swift": "StartPage.swift",
    "Sources/StarterShared/Greeting.swift": "Greeting.swift",
    "Sources/StarterShared/Counter.swift": "common/Counter.swift",
    "Sources/StarterClient/Main.swift": "ClientMain.swift",
    "Sources/StarterServer/Main.swift": "ServerMain.swift",
    "Sources/StarterServer/Handlers.swift": "Handlers.swift",
    "Tests/StarterServerTests/HandlersTests.swift": "HandlersTests.swift",
  },
};

const keywords = `Any Self as associatedtype await break case catch class continue default defer deinit do else enum
  extension fallthrough false fileprivate for func guard if import in init inout internal is let nil open operator
  precedencegroup private protocol public repeat rethrows return self static struct subscript super switch throw
  throws true try typealias var where while`.split(/\s+/);

// Modules that come with Swift, or with the packages of a server. `main` is the name of every program's entry.
const otherModules = `Swift Foundation Dispatch Darwin Builtin Testing XCTest Synchronization Observation Distributed
  RegexBuilder main Atomics Collections DequeModule Hummingbird HummingbirdCore HTTPTypes Logging Metrics Tracing
  Instrumentation ServiceContextModule ServiceLifecycle Configuration Crypto NIO NIOCore NIOPosix NIOHTTP1 NIOHTTP2
  NIOSSL NIOExtras`.split(/\s+/);

function zindariModules() {
  const adapters = readdirSync(join(root, "Adapters"));
  return [join(root, "Sources"), ...adapters.map((name) => join(root, "Adapters", name, "Sources"))]
    .flatMap((folder) => readdirSync(folder));
}

function checkName(name) {
  const refuse = (reason) => {
    throw new Error(`"${name}" cannot name an application: ${reason}. The folder's name is the application's name.`);
  };
  if (!/^[A-Za-z_][A-Za-z0-9_]*$/.test(name) || name === "_") {
    refuse("a Swift module name has only letters without accents, digits and _, and does not start with a digit");
  }
  if (name.length > 100) refuse("it is longer than 100 characters");
  if (keywords.includes(name)) refuse("it is a Swift keyword");
  // Without regard to case, because the usual file system of a Mac has none.
  const taken = (modules) => modules.some((module) => module.toLowerCase() === name.toLowerCase());
  if (taken(zindariModules())) refuse("Zindari has a module with this name");
  if (taken(otherModules)) refuse("Swift or a package that Zindari uses has a module with this name");
}

const statOf = (path) => statSync(path, { throwIfNoEntry: false });

// The path with links resolved and, on a Mac, in the case that is on disk. The end of it may not exist yet.
function realPath(path) {
  return statOf(path) ? realpathSync.native(path) : join(realPath(dirname(path)), basename(path));
}

function checkFolder(folder) {
  const found = statOf(folder);
  if (found && !found.isDirectory()) throw new Error(`${folder} exists and is not a folder.`);
  if (found && readdirSync(folder).length > 0) {
    throw new Error(`${folder} is not empty. Choose a new or an empty folder; nothing is overwritten.`);
  }
  if (`${realPath(folder)}${sep}`.startsWith(`${root}${sep}`)) {
    throw new Error(`${folder} is inside the Zindari checkout. Choose a folder outside it.`);
  }
}

// Reads and fills in every template before anything is written.
function filesFor(form, name) {
  const values = {
    Starter: name,
    WEB_PRODUCT: form === "server" ? `${name}Client` : name,
    // Quoted for the shell.
    ZINDARI_CHECKOUT: `'${root.replaceAll("'", "'\\''")}'`,
    // The templates refer to the checkout relative to their own place in it. Written as the text of a Swift string.
    '"../../..': `"${root.replaceAll("\\", "\\\\").replaceAll('"', '\\"')}`,
  };
  const pattern = /Starter|WEB_PRODUCT|ZINDARI_CHECKOUT|"\.\.\/\.\.\/\.\./g;
  const fill = (text) => text.replace(pattern, (found) => values[found]);
  const read = (source) => {
    const folder = source.includes("/") ? templates : join(templates, form);
    const text = readFileSync(join(folder, source), "utf8");
    // Versions of packages are copied as they are.
    if (source.endsWith(".resolved")) return text;
    const build = () => readFileSync(join(templates, "common", "README.md"), "utf8").trimEnd();
    return fill(source === "README.md" ? text.replace("<!-- build -->", build) : text);
  };
  return Object.entries(forms[form]).map(([path, source]) => [fill(path), read(source)]);
}

// Writes a new application to `folder` and returns the paths of its files. Never replaces a file.
export function createApplication(folder, { server = false, write = writeFileSync } = {}) {
  const target = resolve(folder);
  checkName(basename(target));
  checkFolder(target);
  const written = [];
  try {
    for (const [path, content] of filesFor(server ? "server" : "browser", basename(target))) {
      mkdirSync(dirname(join(target, path)), { recursive: true });
      // `wx` fails if the file exists, even if it appeared after the folder was checked.
      write(join(target, path), content, { flag: "wx" });
      written.push(path);
    }
  } catch (error) {
    const list = written.length > 0 ? `Written and left in place:\n  ${written.join("\n  ")}` : "No file was written.";
    throw new Error(`Could not finish writing to ${target}: ${error.message}\n${list}`);
  }
  return written;
}

function main(options) {
  const server = options.includes("--server");
  const folders = options.filter((option) => option !== "--server");
  if (folders.length !== 1 || folders[0].startsWith("-")) {
    console.error("Usage: node Scripts/create.mjs <folder> [--server]");
    return 64;
  }
  try {
    const written = createApplication(folders[0], { server });
    console.log(`Created ${resolve(folders[0])}:\n  ${written.join("\n  ")}\nREADME.md there says how to build and run it.`);
    return 0;
  } catch (error) {
    console.error(`error: ${error.message}`);
    return 1;
  }
}

if (process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))) {
  process.exit(main(process.argv.slice(2)));
}
