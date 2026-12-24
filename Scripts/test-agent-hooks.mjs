// Runs the commands configured for Claude Code and Codex against a copy of the project with violations in it.
// This proves what the hooks do when an agent calls them. It cannot prove that an agent does call them: each agent
// first has to load and trust its configuration. See CONTRIBUTING.md.
// Usage: node Scripts/test-agent-hooks.mjs
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";
import { makeFixture, makeReporter } from "./standards/fixture.mjs";

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const agents = [
  {
    name: "Claude Code",
    configuration: ".claude/settings.json",
    editTools: ["Edit", "Write"],
    editInput: (path) => ({ file_path: path }),
    environment: (directory) => ({ CLAUDE_PROJECT_DIR: directory }),
  },
  {
    name: "Codex",
    configuration: ".codex/hooks.json",
    editTools: ["apply_patch"],
    editInput: (path) => ({ command: `*** Begin Patch\n*** Update File: ${path}\n*** End Patch` }),
    environment: () => ({}),
  },
];
const violations = {
  "Sources/ZindariUI/Sample.swift": "import Foundation\n\npublic protocol Displaying {}\n\nlet btn = 1  // explains\n",
};
const expected = ["must not import Foundation", "protocol Displaying is not listed", "abbreviated name btn", "comment after code"];

const { expect, finish } = makeReporter("Hook tests passed: both configured commands block violations.");
const fixture = makeFixture(root);

function run(agent, event, input) {
  const { hooks } = JSON.parse(readFileSync(join(root, agent.configuration), "utf8"));
  const commands = (hooks[event] ?? [])
    .filter(({ matcher }) => !matcher || new RegExp(`^(?:${matcher})$`).test(input.tool_name))
    .flatMap((group) => group.hooks.map((hook) => hook.command));
  if (commands.length !== 1) return { status: `${commands.length} commands configured`, stderr: "" };
  return spawnSync("/bin/sh", ["-c", commands[0]], {
    cwd: fixture.directory,
    env: { ...process.env, ...agent.environment(fixture.directory) },
    input: JSON.stringify({ hook_event_name: event, ...input }),
    encoding: "utf8",
  });
}

function testEdits(agent) {
  const cases = [
    ["reference sources", "../zindari-research/references/vue/index.ts", 2],
    ["the generated API record", "docs/api/ZindariUI.txt", 2],
    ["framework sources", "Sources/ZindariUI/Element.swift", 0],
  ];
  for (const tool of agent.editTools) {
    for (const [target, path, status] of cases) {
      const result = run(agent, "PreToolUse", { tool_name: tool, tool_input: agent.editInput(path) });
      expect(`${agent.name}: ${tool} on ${target} returned ${result.status} instead of ${status}`, result.status === status, result.stderr);
    }
  }
}

function testFinish(agent) {
  fixture.with({ "AGENTS.md": "[CODING_STANDARDS.md](CODING_STANDARDS.md)\n" }, () => {
    const clean = run(agent, "Stop", { stop_hook_active: false });
    expect(`${agent.name}: blocked a valid project`, clean.status === 0, clean.stderr);
  });
  fixture.with({ "AGENTS.md": null }, () => {
    const missing = run(agent, "Stop", { stop_hook_active: false });
    expect(`${agent.name}: accepted missing instructions`, missing.status === 2 && missing.stderr.includes("copy-local-documents"), missing.stderr);
  });
  fixture.with({ "AGENTS.md": "[CODING_STANDARDS.md](CODING_STANDARDS.md)\n", ...violations }, () => {
    const blocked = run(agent, "Stop", { stop_hook_active: false });
    expect(`${agent.name}: did not block violations (${blocked.status})`, blocked.status === 2, blocked.stderr);
    for (const message of expected) {
      expect(`${agent.name}: did not report "${message}"`, blocked.stderr.includes(message), blocked.stderr);
    }
    const second = run(agent, "Stop", { stop_hook_active: true });
    expect(`${agent.name}: would block an agent forever`, second.status === 0, second.stderr);
  });
}

try {
  for (const agent of agents) {
    testEdits(agent);
    testFinish(agent);
  }
} finally {
  fixture.remove();
}
finish();
