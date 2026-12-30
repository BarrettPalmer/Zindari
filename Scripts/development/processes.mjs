// Starts the builds and the application's own server.
import { spawn } from "node:child_process";
import { connect } from "node:net";

// Resolves with the output, or fails with everything that the command wrote.
export function run(command, args, cwd) {
  return new Promise((resolve, reject) => {
    const child = spawn(command, args, { cwd, stdio: ["ignore", "pipe", "pipe"] });
    let output = "";
    let everything = "";
    child.stdout.on("data", (part) => { output += part; everything += part; });
    child.stderr.on("data", (part) => { everything += part; });
    child.on("error", reject);
    child.on("close", (code) => (code === 0 ? resolve(output) : reject(new Error(everything))));
  });
}

// Several builds report the same error, with colours, and name long commands in between.
export function explain(output) {
  const lines = output.replace(/\u001b\[[0-9;]*m/g, "").split("\n");
  const errors = new Map();
  for (const [index, line] of lines.entries()) {
    if (/^\/.*\.swift:\d+:\d+: error: /.test(line) && !errors.has(line)) errors.set(line, lines.slice(index, index + 5).join("\n"));
  }
  const found = errors.size > 0 ? [...errors.values()] : lines.filter((line) => /error: /.test(line)).map((line) => line.slice(0, 300));
  return [...new Set(found.length > 0 ? found : lines.slice(-20))].slice(0, 10).join("\n\n");
}

export class ServerProcess {
  #child;
  #options;

  constructor(options) {
    this.#options = options;
  }

  async restart(executable) {
    await this.stop();
    const { port, site } = this.#options;
    if (await accepts(port)) throw new Error(`Another program already uses port ${port}. Choose another PORT.`);
    const env = { ...process.env, HOST: "127.0.0.1", PORT: `${port}`, WEB_FILES: site, ALLOW_HTTP: "true" };
    const child = spawn(executable, [], { env, stdio: "inherit" });
    this.#child = child;
    let failure;
    child.once("error", (error) => { failure = error.message; });
    child.once("exit", (code) => { failure = `The server stopped with status ${code}. The terminal shows why.`; });
    for (let attempt = 0; attempt < 200; attempt += 1) {
      if (failure) throw new Error(failure);
      if (await accepts(port)) return;
      await new Promise((resolve) => setTimeout(resolve, 50));
    }
    throw new Error(`The server does not answer on port ${port}`);
  }

  async stop() {
    const child = this.#child;
    this.#child = undefined;
    if (!child || child.exitCode !== null || child.signalCode !== null || child.pid === undefined) return;
    const exited = new Promise((resolve) => child.once("exit", resolve));
    child.kill("SIGTERM");
    // A request that never ends must not delay the next version.
    const timer = setTimeout(() => child.kill("SIGKILL"), 3000);
    await exited;
    clearTimeout(timer);
  }
}

function accepts(port) {
  return new Promise((resolve) => {
    const socket = connect(port, "127.0.0.1");
    socket.once("connect", () => { socket.destroy(); resolve(true); });
    socket.once("error", () => resolve(false));
  });
}
