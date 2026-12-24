// One hook for every AI agent. Claude Code calls it from .claude/settings.json, Codex from .codex/hooks.json.
// Usage: node Scripts/agent-hook.mjs guard|finish   with the hook event as JSON on standard input.
// Exit code 2 blocks the action and returns the message on standard error to the agent.
import { spawnSync } from "node:child_process";
import { existsSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const mode = process.argv[2];

function block(message) {
  console.error(message);
  process.exit(2);
}

// Claude Code edits name a file. Codex sends a patch whose headers name the files.
function editedPaths(input) {
  if (typeof input.file_path === "string") return [input.file_path];
  const patch = typeof input.command === "string" ? input.command : "";
  return [...patch.matchAll(/^\*\*\* (?:Add File|Update File|Delete File|Move to): (.+)$/gm)].map((match) => match[1]);
}

function guard(event) {
  for (const path of editedPaths(event.tool_input ?? {})) {
    if (/(^|\/)zindari-research\/references\//.test(path)) {
      block(`${path} is reference source, which is read-only. See "Research environment" in AGENTS.md.`);
    }
    if (/(^|\/)docs\/api\/[^/]+\.txt$/.test(path)) {
      block(`${path} is generated. Run 'node Scripts/public-api.mjs --update' if the API change is intended.`);
    }
  }
}

function finish(event) {
  // The agent was already sent back once for this turn. Let it stop and report the failure.
  if (event.stop_hook_active) return;
  if (!existsSync(join(root, "AGENTS.md"))) {
    block("AGENTS.md is missing, because Git does not contain it. Run Scripts/copy-local-documents.sh, then read AGENTS.md.");
  }
  const result = spawnSync(join(root, "Scripts/check.sh"), ["--static"], { cwd: root, encoding: "utf8" });
  if (result.status === 0) return;
  const problems = `${result.stdout}\n${result.stderr}`.split("\n").filter((line) => /error|warning/.test(line));
  block(`Scripts/check.sh --static failed. Fix this, or report it as unresolved:\n${problems.slice(0, 30).join("\n")}`);
}

let event = {};
try {
  event = JSON.parse(readFileSync(0, "utf8") || "{}");
} catch {
  block("agent-hook: the hook event is not valid JSON");
}
if (mode === "guard") guard(event);
else if (mode === "finish") finish(event);
else block(`agent-hook: unknown mode '${mode}'`);
