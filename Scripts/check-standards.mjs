// Enforces CODING_STANDARDS.md. The limits and tables there are the configuration of this check.
// Usage: node Scripts/check-standards.mjs [directory]   (default: the repository)
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { checkCode } from "./standards/code-rules.mjs";
import { loadProject } from "./standards/project.mjs";
import { checkStructure } from "./standards/structure-rules.mjs";

const root = resolve(process.argv[2] ?? join(dirname(fileURLToPath(import.meta.url)), ".."));
const project = loadProject(root);
checkStructure(project);
checkCode(project);

for (const problem of project.problems) console.error(`error: ${problem}`);
if (project.problems.length === 0) console.log("Standards and architecture checks passed.");
process.exit(project.problems.length > 0 ? 1 : 0);
