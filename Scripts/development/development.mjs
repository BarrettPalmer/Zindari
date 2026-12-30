// Shows an application through a server of its own, which adds a small script to each page. The script reloads the page
// after a build and shows the errors of a failed one.
import { createServer, request as send } from "node:http";
import { readFile } from "node:fs/promises";
import { extname, join, resolve, sep } from "node:path";

const SCRIPT = "/zindari-development.js";
const EVENTS = "/zindari-development-events";
const types = {
  ".html": "text/html", ".js": "text/javascript", ".css": "text/css", ".wasm": "application/wasm", ".svg": "image/svg+xml",
  ".json": "application/json", ".png": "image/png",
};

// `site` is the folder of a web build. `target` is the port of a server that answers instead, if the application has one.
export async function startDevelopment({ port, build, site, target, log = console.log }) {
  const pages = new Set();
  let state = { version: 0, problem: "", isBuilding: false };
  let isRunning = false;
  let isOutdated = false;

  const change = (values) => {
    state = { ...state, ...values };
    for (const page of pages) page.write(`data: ${JSON.stringify(state)}\n\n`);
  };
  // A change during a build starts one more build afterwards, however many changes there were.
  const rebuild = async () => {
    isOutdated = true;
    if (isRunning) return;
    isRunning = true;
    while (isOutdated) {
      isOutdated = false;
      await buildOnce(build, change, () => state.version, log);
    }
    isRunning = false;
  };

  const server = createServer((request, response) => {
    if (!isLocal(request.headers.host)) return response.writeHead(403).end();
    const path = request.url.split("?")[0];
    if (path === EVENTS) return follow(response, pages, state);
    if (path === SCRIPT) return sendScript(response);
    if (target) return pass(request, response, target, state.version);
    return sendFile(response, site, path, state.version);
  });
  await new Promise((ready, fail) => server.once("error", fail).listen(port, "127.0.0.1", ready));
  const close = () => new Promise((closed) => { server.close(closed); server.closeAllConnections(); });
  return { address: `http://127.0.0.1:${server.address().port}/`, rebuild, close };
}

async function buildOnce(build, change, version, log) {
  const start = performance.now();
  change({ isBuilding: true });
  try {
    await build();
    log(`Built in ${((performance.now() - start) / 1000).toFixed(1)} seconds`);
    change({ isBuilding: false, problem: "", version: version() + 1 });
  } catch (error) {
    log(error.message);
    change({ isBuilding: false, problem: error.message });
  }
}

// Another website could point its own name at this computer and read the application through it.
function isLocal(host = "") {
  return ["127.0.0.1", "localhost"].includes(host.replace(/:\d+$/, ""));
}

function follow(response, pages, state) {
  response.writeHead(200, { "content-type": "text/event-stream", "cache-control": "no-store" });
  response.write(`data: ${JSON.stringify(state)}\n\n`);
  pages.add(response);
  response.on("close", () => pages.delete(response));
}

async function sendScript(response) {
  const content = await readFile(new URL("page-script.js", import.meta.url));
  response.writeHead(200, { "content-type": "text/javascript", "cache-control": "no-store" }).end(content);
}

const addScript = (html, version) =>
  html.replace("</head>", `<script type="module" src="${SCRIPT}?version=${version}"></script></head>`);

function sendWaitingPage(response, version) {
  response.writeHead(503, { "content-type": "text/html", "cache-control": "no-store" })
    .end(addScript("<!doctype html><html lang=\"en\"><head><title>Zindari</title></head><body><p>Building</p></body></html>", version));
}

async function sendFile(response, site, path, version) {
  let file;
  try {
    file = resolve(site, `.${decodeURIComponent(path === "/" ? "/index.html" : path)}`);
  } catch {
    return response.writeHead(400).end();
  }
  if (!file.startsWith(resolve(site) + sep)) return response.writeHead(404).end();
  try {
    const content = await readFile(file);
    const type = types[extname(file)] ?? "application/octet-stream";
    response.writeHead(200, { "content-type": type, "cache-control": "no-store" });
    return response.end(type === "text/html" ? addScript(content.toString(), version) : content);
  } catch {
    if (path === "/") return sendWaitingPage(response, version);
    return response.writeHead(404).end();
  }
}

// Keeps `Host`, which the application compares with the origin of a request.
function pass(request, response, port, version) {
  const headers = { ...request.headers };
  // The script can only be added to a page that is not compressed, and an unchanged page would come without it.
  for (const name of ["accept-encoding", "if-none-match"]) delete headers[name];
  const onward = send({ host: "127.0.0.1", port, method: request.method, path: request.url, headers }, async (answer) => {
    const isPage = answer.headers["content-type"]?.startsWith("text/html") && request.method === "GET";
    if (!isPage) {
      response.writeHead(answer.statusCode, answer.headers);
      return answer.pipe(response);
    }
    const parts = [];
    for await (const part of answer) parts.push(part);
    const content = Buffer.from(addScript(Buffer.concat(parts).toString(), version));
    return response.writeHead(answer.statusCode, { ...answer.headers, "content-length": content.length }).end(content);
  });
  onward.on("error", () => (response.headersSent ? response.destroy() : sendWaitingPage(response, version)));
  response.on("close", () => onward.destroy());
  request.pipe(onward);
}
