// A temporary copy of the project in which tests can break rules safely.
import { execFileSync } from "node:child_process";
import { cpSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { loadProject } from "./project.mjs";

export function makeFixture(root) {
  const directory = mkdtempSync(join(tmpdir(), "zindari-fixture-"));
  for (const file of loadProject(root).files) {
    mkdirSync(dirname(join(directory, file)), { recursive: true });
    cpSync(join(root, file), join(directory, file));
  }
  execFileSync("git", ["init", "--quiet", directory]);
  return {
    directory,
    // Applies `changes` (path to new content, or null to delete), runs `body`, then restores the files. Local
    // documents may be absent; a change to one then starts from an empty file.
    with(changes, body) {
      const originals = new Map();
      for (const [file, content] of Object.entries(changes)) {
        const path = join(directory, file);
        originals.set(path, readIfPresent(path));
        mkdirSync(dirname(path), { recursive: true });
        if (content === null) rmSync(path, { force: true });
        else writeFileSync(path, typeof content === "function" ? content(originals.get(path)?.toString() ?? "") : content);
      }
      try {
        return body();
      } finally {
        for (const [path, content] of originals) {
          if (content === undefined) rmSync(path, { force: true });
          else writeFileSync(path, content);
        }
      }
    },
    remove: () => rmSync(directory, { recursive: true, force: true }),
  };
}

function readIfPresent(path) {
  try {
    return readFileSync(path);
  } catch (error) {
    if (error.code === "ENOENT") return undefined;
    throw error;
  }
}

export function makeReporter(success) {
  let failures = 0;
  return {
    expect(name, condition, detail = "") {
      if (condition) return;
      failures += 1;
      console.error(`error: ${name}${detail && `\n  ${detail}`}`);
    },
    finish() {
      if (failures === 0) console.log(success);
      process.exitCode = failures > 0 ? 1 : 0;
    },
  };
}
