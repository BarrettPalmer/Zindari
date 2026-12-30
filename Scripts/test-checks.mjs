// Proves that the standards check accepts the project and rejects each kind of violation.
// Usage: node Scripts/test-checks.mjs
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { checkCode } from "./standards/code-rules.mjs";
import { makeFixture, makeReporter } from "./standards/fixture.mjs";
import { loadProject } from "./standards/project.mjs";
import { checkStructure } from "./standards/structure-rules.mjs";

const UI = "Sources/ZindariUI/Sample.swift";
const SIGNALS = "Sources/ZindariSignals/Sample.swift";
const STANDARDS = "CODING_STANDARDS.md";
const lines = (count, text) => Array.from({ length: count }, (_, index) => text.replace("#", index)).join("\n");
const body = (count) => `func sample() {\n${lines(count, "run(#)")}\n}\n`;
const block = lines(9, "let value# = make(first: #, second: #)");
const addRow = (after, row) => (text) => text.replace(after, `${after}\n${row}`);
const bridgeRow = "| CZindariWebBridge | bridge | none |";
const hostRow = "| RenderHost | ZindariUI | Displays elements on one platform |";

const violations = [
  ["long file", { [UI]: lines(301, "let value# = 1") }, "file has 301 lines"],
  ["long function", { [UI]: body(41) }, "function sample has 43 lines"],
  ["long structure", { [UI]: `struct Sample {\n${lines(200, "let value# = 1")}\n}\n` }, "struct Sample has 202 lines"],
  ["long class", { [UI]: `final class Sample {\n${lines(200, "let value# = 1")}\n}\n` }, "class Sample has 202 lines"],
  ["long JavaScript function", { "Runtime/sample.js": `function sample() {\n${lines(41, "  run(#);")}\n}\n` }, "function sample has 43 lines"],
  ["deep nesting", { [UI]: `func sample() {${"if ready {".repeat(5)}${"}".repeat(5)}}\n` }, "nests 5 levels"],
  ["many parameters", { [UI]: "func sample(a: A, b: A, c: A, d: A, e: A, f: A, g: A) {}\n" }, "has 7 parameters"],
  ["duplicated code", { [UI]: `func sample() {\n${block}\n}\n`, [SIGNALS]: `func other() {\n${block}\n}\n` }, "repeats at least"],
  ["unknown folder", { "Helpers/note.txt": "note\n" }, "folder Helpers is not listed"],
  ["source in the root folder", { "Sample.swift": "let value = 1\n" }, "do not belong in the root"],
  ["JavaScript in an application", { "Examples/Tasks/sample.js": "run();\n" }, "may contain JavaScript"],
  ["unlisted module", { "Sources/ZindariExtra/Sample.swift": "let value = 1\n" }, "module ZindariExtra is not listed"],
  ["import of a higher module", { [SIGNALS]: "import ZindariUI\n" }, "ZindariSignals must not import ZindariUI"],
  ["import of Foundation", { [UI]: "import Foundation\n" }, "ZindariUI must not import Foundation"],
  ["import with an attribute", { [UI]: "@preconcurrency internal import struct Foundation.URL\n" }, "must not import Foundation"],
  ["database driver outside an adapter", { [STANDARDS]: addRow(bridgeRow, "| ZindariData | server | PostgresNIO |") }, "only adapters may import external code"],
  ["adapter that imports the client", { "Adapters/ZindariHummingbird/Sources/ZindariHummingbird/Sample.swift": "import ZindariWeb\n" }, "ZindariHummingbird must not import ZindariWeb"],
  ["adapter in the main package", { "Sources/ZindariHummingbird/Sample.swift": "import Hummingbird\n" }, "ZindariHummingbird belongs in Adapters"],
  ["module in the adapters folder", { "Adapters/ZindariServer/Sources/ZindariServer/Sample.swift": "let value = 1\n" }, "ZindariServer belongs in Sources"],
  ["build tool in the wrong folder", { "Sources/ZindariPageList/Sample.swift": "let value = 1\n" }, "ZindariPageList belongs in Plugins"],
  ["module in the plugins folder", { "Plugins/ZindariServer/Sample.swift": "let value = 1\n" }, "ZindariServer belongs in Sources"],
  ["unlisted build tool", { "Plugins/ZindariExtra/Sample.swift": "let value = 1\n" }, "module ZindariExtra is not listed"],
  ["build tool that imports the framework", { "Plugins/ZindariPageList/Sample.swift": "import ZindariUI\n" }, "ZindariPageList must not import ZindariUI"],
  ["package in a build tool", { [STANDARDS]: addRow(bridgeRow, "| ZindariData | build | SwiftSyntax |") }, "only adapters may import external code"],
  ["framework that imports a build tool", { [STANDARDS]: addRow(bridgeRow, "| ZindariData | shared | ZindariPageList |") }, "must not import ZindariPageList (build)"],
  ["unnamed trap in an adapter", { "Adapters/ZindariHummingbird/Sources/ZindariHummingbird/Sample.swift": 'func sample() { fatalError("no") }\n' }, "trap message must start"],
  ["client that imports the server", { [STANDARDS]: addRow(bridgeRow, "| ZindariPage | client | ZindariServer |") }, "ZindariPage (client) must not import ZindariServer (server)"],
  ["server that imports the client", { [STANDARDS]: addRow(bridgeRow, "| ZindariData | server | ZindariWeb |") }, "ZindariData (server) must not import ZindariWeb (client)"],
  ["browser application that imports the server", { "Examples/Tasks/Sources/Tasks/Sample.swift": "import ZindariServer\nimport ZindariWeb\n" }, "browser code must not import ZindariServer"],
  ["unlisted protocol", { [UI]: "public protocol Displaying {}\n" }, "protocol Displaying is not listed"],
  ["two protocols with one responsibility", { [STANDARDS]: addRow(hostRow, "| Display | ZindariUI | Displays elements on one platform |") }, "have the same responsibility"],
  ["repeated type", { [SIGNALS]: "public struct Text {}\n" }, "is already declared in"],
  ["layer that only forwards", { [UI]: "struct Sample {\n  func load() { store.load() }\n  func save() { store.save() }\n}\n" }, "only forwards calls"],
  ["lowercase type", { [UI]: "struct sample {}\n" }, "must be UpperCamelCase"],
  ["uppercase function", { [UI]: "func Sample() {}\n" }, "must be lowerCamelCase"],
  ["uppercase enumeration case", { [UI]: "enum Sample {\n  case Ready(at: Int)\n}\n" }, "must be lowerCamelCase"],
  ["vague type name", { [UI]: "struct ViewManager {}\n" }, "vague type name ViewManager"],
  ["vague file name", { "Sources/ZindariUI/Utils.swift": "let value = 1\n" }, "vague file name Utils"],
  ["abbreviation", { [UI]: "let btn = 1\n" }, "abbreviated name btn"],
  ["test file name", { "Tests/ZindariUITests/Sample.swift": "let value = 1\n" }, "test file names end in Tests"],
  ["block comment", { [UI]: "/* Explains. */\nlet value = 1\n" }, "block comment"],
  ["comment after code", { [UI]: "let value = 1 // explains\n" }, "comment after code"],
  ["disabled code", { [UI]: "// let value = make(1)\n" }, "disabled code"],
  ["unfinished work", { [UI]: `// TO${"DO"}: finish this\n` }, "belongs in ROADMAP.md"],
  ["comment that repeats a name", { [UI]: "/// The row count.\nlet rowCount = 1\n" }, "repeats the name"],
  ["authorship comment", { [UI]: "// Generated by an assistant.\nlet value = 1\n" }, "who or what wrote the code"],
  ["long comment", { [UI]: `${lines(4, "// Reason number #.")}\nlet value = 1\n` }, "more than 3 comment lines"],
  ["unnamed trap", { [UI]: 'func sample() { fatalError("no") }\n' }, "trap message must start"],
  ["discarded error", { [UI]: "let value = try? load()\n" }, "try? discards an error"],
  ["empty catch", { [UI]: `func sample() { do { try load() } catch ${"{"}} }\n` }, "empty catch"],
  ["unexplained unsafe code", { [UI]: "nonisolated(unsafe) var value = 1\n" }, "unsafe construct"],
  ["printing", { [UI]: "func sample() { print(1) }\n" }, "must not print"],
  ["disabled test", { "Tests/ZindariUITests/SampleTests.swift": "@Test(.disabled()) func sample() {}\n" }, "disabled test"],
  ["skipped browser test", { "Tests/Browser/sample.spec.js": `test${"."}skip("sample", () => {});\n` }, "skipped test"],
  ["markup in the runtime", { "Runtime/sample.js": "node.innerHTML = text;\n" }, "strings as markup"],
  ["dependency of the runtime", { "Runtime/sample.js": 'import sample from "sample";\n' }, "has no dependencies"],
  ["secret", { "Scripts/sample.txt": `gh${"p"}_${"a".repeat(36)}\n` }, "possible secret"],
  ["former name", { "README.md": `${"va"}${"yro"}\n` }, "former project name"],
  ["former name in a local document", { "ROADMAP.md": `${"Va"}${"yro"}\n` }, "ROADMAP.md:1: former project name"],
  ["missing document", { "SECURITY.md": null }, "required document is missing"],
  ["agent instructions without the standards", { "AGENTS.md": "# Instructions\n" }, "must link to CODING_STANDARDS.md"],
  ["copied standards", { "AGENTS.md": (text) => `${text}\n- Recoverable failures throw. Programming errors trap with a message starting \`Zindari:\`.\n` }, "copies CODING_STANDARDS.md"],
];

const { expect, finish } = makeReporter(`Self-tests passed: ${violations.length} kinds of violation are rejected.`);
const fixture = makeFixture(join(dirname(fileURLToPath(import.meta.url)), ".."));
const problems = () => {
  const project = loadProject(fixture.directory);
  checkStructure(project);
  checkCode(project);
  return project.problems;
};
const isRefused = (changes) => fixture.with(changes, () => {
  try {
    problems();
    return false;
  } catch (error) {
    return error.message.includes("no valid limit");
  }
});

try {
  const baseline = problems();
  expect("the project itself is rejected", baseline.length === 0, baseline.join("\n  "));
  for (const [name, changes, message] of violations) {
    const found = fixture.with(changes, problems);
    expect(`accepted: ${name}`, found.some((problem) => problem.includes(message)), found.join("\n  "));
  }
  expect("accepted: standards without limits", isRefused({ [STANDARDS]: (text) => text.replace("| Function lines | 40 |\n", "") }));
  const valid = '// The host calls this from one thread.\nnonisolated(unsafe) var sample = "{{ /* text */ // text"\n';
  const rejected = fixture.with({ [UI]: valid }, problems);
  expect("rejected valid code", rejected.length === 0, rejected.join("\n  "));
  const checkout = { "AGENTS.md": null, "CLAUDE.md": null, "ROADMAP.md": null };
  const missing = fixture.with(checkout, problems);
  expect("rejected a checkout without local documents", missing.length === 0, missing.join("\n  "));
} finally {
  fixture.remove();
}
finish();
