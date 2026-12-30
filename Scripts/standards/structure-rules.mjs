// Folders, modules, layers, abstractions and documents.
import { insidePackage } from "./project.mjs";
import { codeOnly, lineAt, swiftFunctions, swiftTypes } from "./source.mjs";

const STANDARDS = "CODING_STANDARDS.md";
const IMPORT = /^[ \t]*(?:@\w+(?:\([^)]*\))?\s+)*(?:(?:public|package|internal|fileprivate|private)\s+)?import\s+(?:(?:struct|class|enum|protocol|func|var|let|typealias)\s+)?(\w+)/gm;
const LAYERS = {
  shared: ["shared"],
  client: ["shared", "client", "bridge"],
  server: ["shared", "server"],
  adapter: ["shared", "server"],
  bridge: [],
  build: [],
};
// Tools that run during a build are not part of an application, so they may use what every Swift toolchain contains.
const BUILD_IMPORTS = ["Foundation", "PackagePlugin"];
const MARKUP = /innerHTML|outerHTML|insertAdjacentHTML|document\.write|\beval\(|new Function/;

const importsIn = (code) => [...code.matchAll(IMPORT)].map((match) => ({ name: match[1], line: lineAt(code, match.index + match[0].length) }));

function checkFolders(project) {
  for (const file of project.files) {
    const [folder, ...rest] = file.split("/");
    if (rest.length === 0) {
      if (/\.(swift|m?js|c|h)$/.test(file) && file !== "Package.swift") project.report(file, 1, "source files do not belong in the root folder");
    } else if (!project.rules.folders.includes(folder)) {
      project.report(file, 1, `folder ${folder} is not listed in ${STANDARDS}`);
    }
    if (/^(Examples|Benchmarks|Sources|Adapters|Plugins)\/.*\.(m?js|ts|jsx|tsx)$/.test(file)) project.report(file, 1, "only Runtime, Tests/Browser and Scripts may contain JavaScript");
    if (/^Runtime\/.*\.js$/.test(file)) {
      project.read(file).split("\n").forEach((line, index) => {
        if (MARKUP.test(line)) project.report(file, index + 1, "the browser runtime must not interpret strings as markup or code");
        if (/^\s*import\b(?!.*from "\.\/)|\bimport\(/.test(line)) project.report(file, index + 1, "the browser runtime has no dependencies");
      });
    }
  }
}

function checkModuleTable(project) {
  const { modules } = project.rules;
  for (const [name, { layer, imports }] of modules) {
    if (!LAYERS[layer]) {
      project.report(STANDARDS, 1, `module ${name} has unknown layer ${layer}`);
      continue;
    }
    for (const imported of imports) {
      const target = modules.get(imported);
      const isAllowed = layer === "adapter" || (layer === "build" && BUILD_IMPORTS.includes(imported));
      if (!target && !isAllowed) project.report(STANDARDS, 1, `${name} lists ${imported}, but only adapters may import external code`);
      if (target && !LAYERS[layer].includes(target.layer)) {
        project.report(STANDARDS, 1, `${name} (${layer}) must not import ${imported} (${target.layer})`);
      }
    }
  }
}

function checkImports(project) {
  const { modules } = project.rules;
  const isServerSide = (name) => ["server", "adapter"].includes(modules.get(name)?.layer);
  const homes = { adapter: "Adapters", build: "Plugins" };
  for (const file of project.files.filter((name) => name.endsWith(".swift"))) {
    const [folder, module] = insidePackage(file).split("/");
    const imports = importsIn(codeOnly(project.read(file)));
    const isModule = ["Sources", "Plugins"].includes(folder);
    const home = homes[modules.get(module)?.layer] ?? "Sources";
    if (isModule && modules.has(module) && file.split("/")[0] !== home) project.report(file, 1, `${module} belongs in ${home}`);
    if (isModule && !modules.has(module)) {
      project.report(file, 1, `module ${module} is not listed in ${STANDARDS}`);
    } else if (isModule) {
      for (const { name, line } of imports) {
        if (!modules.get(module).imports.includes(name)) project.report(file, line, `${module} must not import ${name}`);
      }
    }
    if (folder === "Tests" && module !== "Browser" && !modules.has(module.replace(/Tests$/, ""))) project.report(file, 1, `folder ${module} does not match a module`);
    if (isModule || !imports.some(({ name }) => modules.get(name)?.layer === "client")) continue;
    for (const { name, line } of imports) {
      if (isServerSide(name)) project.report(file, line, `browser code must not import ${name}, which is server code`);
    }
  }
}

function forwardsOnly(type) {
  const functions = swiftFunctions(type.body).filter((item) => item.name !== "init");
  return functions.length >= 2 && functions.every((item) =>
    new RegExp(`^\\s*(?:return\\s+)?(?:try\\s+)?(?:await\\s+)?(?:self\\.)?\\w+\\.${item.name.replace(/\W/g, "\\$&")}\\([^{}]*\\)\\s*$`).test(item.body));
}

function checkAbstractions(project) {
  const { abstractions } = project.rules;
  const purposes = new Map();
  for (const { name, purpose } of abstractions) {
    const key = purpose.toLowerCase();
    if (purposes.has(key)) project.report(STANDARDS, 1, `${name} and ${purposes.get(key)} have the same responsibility`);
    purposes.set(key, name);
  }
  const owners = new Map();
  const declared = new Set();
  for (const file of project.files.filter((name) => /^Sources\/.*\.swift$/.test(insidePackage(name)))) {
    const module = insidePackage(file).split("/")[1];
    for (const type of swiftTypes(codeOnly(project.read(file)))) {
      const report = (message) => project.report(file, type.line, message);
      if (type.kind === "protocol") {
        declared.add(`${module}.${type.name}`);
        if (!abstractions.some((item) => item.name === type.name && item.module === module)) report(`protocol ${type.name} is not listed in ${STANDARDS}`);
      } else if (type.kind !== "extension" && forwardsOnly(type)) report(`${type.name} only forwards calls to another type`);
      if (type.kind === "extension" || !type.isPublic) continue;
      const owner = owners.get(type.name);
      if (owner && owner !== module) report(`${type.name} is already declared in ${owner}`);
      owners.set(type.name, module);
    }
  }
  for (const { name, module } of abstractions) {
    if (!declared.has(`${module}.${name}`)) project.report(STANDARDS, 1, `protocol ${name} does not exist in ${module}`);
  }
}

function checkDocuments(project) {
  for (const document of project.rules.documents) {
    if (!project.files.includes(document) && !project.isIgnored(document)) project.report(document, 1, "required document is missing");
  }
  const standards = new Set(project.read(STANDARDS).split("\n").map((line) => line.trim()).filter((line) => line.length >= 40));
  for (const file of project.files.filter((name) => /(^|\/)(AGENTS|CLAUDE)[^/]*\.md$/.test(name))) {
    const source = project.read(file);
    if (!source.includes(`](${STANDARDS})`)) project.report(file, 1, `must link to ${STANDARDS}`);
    source.split("\n").forEach((line, index) => {
      if (standards.has(line.trim())) project.report(file, index + 1, `copies ${STANDARDS}; link to it instead`);
    });
  }
}

export function checkStructure(project) {
  checkFolders(project);
  checkModuleTable(project);
  checkImports(project);
  checkAbstractions(project);
  checkDocuments(project);
}
