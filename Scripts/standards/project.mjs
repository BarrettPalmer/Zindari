// Reads the project's files and the tables in CODING_STANDARDS.md, which are the only definition of the rules.
import { execFileSync, spawnSync } from "node:child_process";
import { existsSync, readFileSync, statSync } from "node:fs";
import { join } from "node:path";

const STANDARDS = "CODING_STANDARDS.md";
const GENERATED = /(^|\/)(\.build|node_modules|dist|test-results)\//;

// An adapter is a package of its own, `Adapters/<Name>`, with the same layout as the project: Sources and Tests. Returns
// the path inside its package, so that the same rules apply to both.
export const insidePackage = (file) => file.replace(/^Adapters\/[^/]+\/(?=(?:Sources|Tests)\/)/, "");

function readTable(markdown, heading) {
  const section = markdown.split(/^## /m).find((part) => part.startsWith(`${heading}\n`));
  const rows = (section ?? "").split("\n").filter((line) => line.startsWith("|")).slice(2)
    .map((line) => line.split("|").slice(1, -1).map((cell) => cell.trim()));
  if (rows.length === 0) throw new Error(`${STANDARDS} has no table under "${heading}"`);
  return rows;
}

function readRules(markdown) {
  const limits = Object.fromEntries(readTable(markdown, "Limits").map(([name, value]) => [name, Number(value)]));
  const limit = (name) => {
    if (!Number.isInteger(limits[name]) || limits[name] < 1) throw new Error(`${STANDARDS} has no valid limit "${name}"`);
    return limits[name];
  };
  return {
    limits: {
      file: limit("File lines"), type: limit("Type lines"), function: limit("Function lines"),
      nesting: limit("Function nesting"), parameters: limit("Function parameters"),
      comment: limit("Comment lines in a row"), documentation: limit("Documentation lines in a row"),
      repeated: limit("Repeated tokens"),
    },
    folders: readTable(markdown, "Folders").map(([folder]) => folder),
    modules: new Map(readTable(markdown, "Modules").map(([name, layer, imports]) =>
      [name, { layer, imports: imports === "none" ? [] : imports.split(",").map((item) => item.trim()) }])),
    abstractions: readTable(markdown, "Abstractions").map(([name, module, purpose]) => ({ name, module, purpose })),
    documents: readTable(markdown, "Required documents").map(([path]) => path),
  };
}

export function loadProject(root) {
  const list = (...options) => execFileSync("git", ["ls-files", "-z", ...options], { cwd: root, maxBuffer: 1 << 28 })
    .toString().split("\0").filter((file) => file && existsSync(join(root, file)) && statSync(join(root, file)).isFile());
  // The owner keeps some documents out of Git. They are checked like the others where they exist.
  const localDocuments = list("--others", "--ignored", "--exclude-standard", "--", "*.md")
    .filter((file) => !GENERATED.test(file));
  const files = [...new Set([...list("--cached", "--others", "--exclude-standard"), ...localDocuments])];
  const problems = [];
  const contents = new Map();
  return {
    root,
    files,
    problems,
    rules: readRules(readFileSync(join(root, STANDARDS), "utf8")),
    isIgnored: (file) => spawnSync("git", ["check-ignore", "--quiet", "--no-index", file], { cwd: root }).status === 0,
    read(file) {
      if (!contents.has(file)) contents.set(file, readFileSync(join(root, file), "utf8"));
      return contents.get(file);
    },
    report(file, line, message) {
      problems.push(`${file}:${line}: ${message}`);
    },
  };
}
