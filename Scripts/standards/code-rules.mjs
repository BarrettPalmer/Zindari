// Limits, naming, comments, errors, safety and duplication.
import { basename } from "node:path";
import { insidePackage } from "./project.mjs";
import {
  codeOnly, commentsIn, javaScriptFunctions, lineAt, maximumDepth, swiftFunctions, swiftTypes,
} from "./source.mjs";

const VAGUE = /(Manager|Helper|Helpers|Util|Utils|Utilities|Common|Misc)$/;
const ABBREVIATIONS = /^(btn|msg|idx|ctx|cfg|mgr|tmp|cnt|elem|evt|cb|fn|arr|val|res|req|resp|impl|num|str|desc|prev|curr)$/i;
const AUTHORSHIP = /\b(claude|codex|copilot|chatgpt|co-authored|(written|generated|authored) by)\b/i;
const DISABLED_CODE = /^(?:(?:let|var|func|import|return|if|for|guard|struct|class|const|switch|while)\b.*[={(;]|[\w.]+\([^)]*\);?$|[}{]+$|.*;$)/;
const FILLER = new Set(["the", "a", "an", "of", "this", "is", "returns", "gets", "sets", "for", "to", "and"]);
// Joined here so that this file does not contain the names it rejects.
const FORMER_NAME = new RegExp(["v[ae]", "yro"].join(""), "i");
const SECRET = /-----BEGIN [A-Z ]*PRIVATE KEY-----|\bAKIA[0-9A-Z]{16}\b|\bgh[pousr]_[A-Za-z0-9]{36,}\b|\bsk-[A-Za-z0-9_-]{32,}\b/;

const words = (text) => text.replace(/([a-z])([A-Z])/g, "$1 $2").toLowerCase().match(/[a-z]+/g) ?? [];

function checkLimits(project, file, source, code) {
  const { limits } = project.rules;
  const report = (line, message) => project.report(file, line, message);
  const lines = source.replace(/\n$/, "").split("\n").length;
  if (lines > limits.file) report(1, `file has ${lines} lines (limit ${limits.file})`);
  const isSwift = file.endsWith(".swift");
  for (const item of isSwift ? swiftFunctions(code) : javaScriptFunctions(code)) {
    if (item.lines > limits.function) report(item.line, `function ${item.name} has ${item.lines} lines (limit ${limits.function})`);
    if (!isSwift) continue;
    const depth = maximumDepth(item.body);
    if (depth > limits.nesting) report(item.line, `function ${item.name} nests ${depth} levels (limit ${limits.nesting})`);
    if (item.parameters > limits.parameters) report(item.line, `function ${item.name} has ${item.parameters} parameters (limit ${limits.parameters})`);
  }
  if (!isSwift) return;
  for (const type of swiftTypes(code)) {
    if (type.lines > limits.type) report(type.line, `${type.kind} ${type.name} has ${type.lines} lines (limit ${limits.type})`);
  }
}

function checkNames(project, file, code) {
  const report = (index, message) => project.report(file, lineAt(code, index), message);
  const name = basename(file, ".swift");
  if (!/^[A-Z][A-Za-z0-9]*$/.test(name)) project.report(file, 1, "Swift file names are UpperCamelCase");
  if (VAGUE.test(name)) project.report(file, 1, `vague file name ${name}`);
  if (/^Tests\/\w+Tests\//.test(file) && !name.endsWith("Tests")) project.report(file, 1, "test file names end in Tests");
  for (const match of code.matchAll(/\b(?:struct|class|enum|protocol|actor|typealias)\s+(?!func\b|var\b|let\b)(\w+)/g)) {
    if (!/^[A-Z]/.test(match[1])) report(match.index, `type ${match[1]} must be UpperCamelCase`);
    if (VAGUE.test(match[1])) report(match.index, `vague type name ${match[1]}`);
  }
  for (const match of code.matchAll(/\b(?:let|var|func|case)\s+(\w+)/g)) {
    const rest = code.slice(match.index, code.indexOf("\n", match.index));
    // `case UInt8(ascii: ...):` in a switch matches a value; it declares nothing.
    const isPattern = /^case\b.*\)\s*:/.test(rest);
    if (/^[A-Z]/.test(match[1]) && !isPattern) report(match.index, `${match[1]} must be lowerCamelCase`);
    if (ABBREVIATIONS.test(match[1])) report(match.index, `abbreviated name ${match[1]}`);
  }
}

function repeatsDeclaration(comment, followingLine) {
  const declared = /\b(?:let|var|func|case|struct|class|enum|protocol)\s+(\w+)/.exec(followingLine);
  if (!declared) return false;
  const known = new Set(words(declared[1]));
  const meaningful = words(comment).filter((word) => !FILLER.has(word));
  return meaningful.every((word) => known.has(word));
}

function checkComments(project, file, source) {
  const { limits } = project.rules;
  const lines = source.split("\n");
  let run = { kind: "", length: 0, line: 0 };
  for (const { text, line, followsCode } of commentsIn(source)) {
    const report = (message) => project.report(file, line, message);
    const kind = text.startsWith("///") ? "documentation" : "comment";
    run = run.kind === kind && run.line === line - 1 ? { kind, length: run.length + 1, line } : { kind, length: 1, line };
    if (run.length === limits[kind] + 1) report(`more than ${limits[kind]} ${kind} lines in a row`);
    const content = text.replace(/^\/+\s*/, "").trim();
    if (text.startsWith("/*")) report("block comment");
    if (followsCode) report("comment after code; put it on its own line");
    if (AUTHORSHIP.test(content)) report("comment about who or what wrote the code");
    if (kind === "comment" && DISABLED_CODE.test(content)) report("disabled code");
    if (run.length === 1 && repeatsDeclaration(content, lines[line] ?? "")) report("comment repeats the name of the declaration");
  }
}

function checkSafety(project, file, source, code) {
  const lines = source.split("\n");
  const patterns = [
    [/nonisolated\(unsafe\)|@unchecked\s+Sendable|unowned\(unsafe\)|\bunsafeBitCast\b|\bUnmanaged\b/, "unsafe construct"],
    [/\btry\?/, "try? discards an error"],
  ];
  code.split("\n").forEach((line, index) => {
    const explained = lines.slice(Math.max(0, index - 3), index).some((nearby) => /^\s*\/\//.test(nearby));
    for (const [pattern, name] of patterns) {
      if (pattern.test(line) && !explained) project.report(file, index + 1, `${name} without a comment that explains why`);
    }
    if (/\.disabled\(|\bwithKnownIssue\b/.test(line)) project.report(file, index + 1, "disabled test");
    if (/\b(?:print|debugPrint|dump)\(/.test(line) && insidePackage(file).startsWith("Sources/")) {
      project.report(file, index + 1, "framework code must not print");
    }
  });
  if (!insidePackage(file).startsWith("Sources/")) return;
  for (const match of source.matchAll(/\b(?:fatalError|preconditionFailure)\(\s*("[^"]*)?/g)) {
    if (!match[1]?.startsWith('"Zindari: ')) project.report(file, lineAt(source, match.index), 'trap message must start with "Zindari: "');
  }
}

function checkJavaScript(project, file, source) {
  source.split("\n").forEach((line, index) => {
    const report = (message) => project.report(file, index + 1, message);
    if (/\b(?:test|describe|it)\.(?:only|skip|fixme)\(/.test(line)) report("focused or skipped test");
    if (/^\s*debugger\b/.test(line)) report("debugger statement");
    if (/^\s*\/\*/.test(line)) report("block comment");
  });
}

function checkText(project, file, source) {
  source.split("\n").forEach((line, index) => {
    const report = (message) => project.report(file, index + 1, message);
    if (SECRET.test(line)) report("possible secret");
    if (FORMER_NAME.test(line)) report("former project name; use Zindari, and zindari for commands and packages");
    if (/^\s*(?:\/\/|#|\*).*\b(?:TODO|FIXME|XXX|HACK)\b/.test(line) && !file.endsWith(".md")) report("unfinished work belongs in ROADMAP.md");
    if (/\bcatch\b[^{]*\{\s*\}/.test(line)) report("empty catch discards an error");
  });
  if (FORMER_NAME.test(file)) project.report(file, 1, "former project name in a path");
}

function checkDuplication(project, sources) {
  const size = project.rules.limits.repeated;
  const seen = new Map();
  for (const [file, code] of sources) {
    const tokens = [...code.matchAll(/\w+|[^\s\w]/g)];
    let next = 0;
    for (let start = 0; start + size <= tokens.length; start += 1) {
      const key = tokens.slice(start, start + size).map((token) => token[0]).join(" ");
      const line = lineAt(code, tokens[start].index);
      const first = seen.get(key);
      if (!first) seen.set(key, `${file}:${line}`);
      else if (start >= next && first !== `${file}:${line}`) {
        project.report(file, line, `repeats at least ${size} tokens from ${first}`);
        next = start + size;
      }
    }
  }
}

export function checkCode(project) {
  const duplicates = new Map();
  for (const file of project.files) {
    if (/\.(png|ico|wasm|woff2?)$/.test(file)) continue;
    const source = project.read(file);
    const isSwift = file.endsWith(".swift");
    const isManifest = basename(file) === "Package.swift";
    checkText(project, file, source);
    if (/\.m?js$/.test(file)) checkJavaScript(project, file, source);
    if (!isSwift && !/\.m?js$/.test(file)) continue;
    const code = isSwift ? codeOnly(source) : source;
    checkLimits(project, file, source, code);
    if (/^(Sources|Examples|Benchmarks|Plugins)\//.test(insidePackage(file)) && !isManifest) duplicates.set(file, code);
    if (!isSwift || isManifest) continue;
    checkNames(project, file, code);
    checkComments(project, file, source);
    checkSafety(project, file, source, code);
  }
  checkDuplication(project, duplicates);
}
