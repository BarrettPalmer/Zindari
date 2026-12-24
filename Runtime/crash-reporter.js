// Swift stops with a bare "unreachable" error. This adds what is known, tells the user, and keeps later events away
// from an application whose state can no longer be trusted.
export class CrashReporter {
  #root;
  #reported = "";
  #output = "";
  hasCrashed = false;

  constructor(root) {
    this.#root = root;
  }

  // Remembers a message that Swift sends just before it stops.
  note(message) {
    this.#reported = message;
  }

  // Swift's own message, which only builds with the full SDK write to standard error. Other output is not a cause.
  noteOutput(text) {
    if (text.includes("Fatal error")) this.#output = text;
  }

  guard(activity, work) {
    if (this.hasCrashed) return undefined;
    try {
      return work();
    } catch (error) {
      this.report(activity, error);
      return undefined;
    }
  }

  report(activity, cause) {
    this.hasCrashed = true;
    const isTrap = cause instanceof WebAssembly.RuntimeError;
    const unknown = "Swift stopped at a run-time check, such as fatalError, an index out of range or an arithmetic"
      + " overflow. This build contains no message for it";
    const detail = this.#reported || this.#output || (isTrap ? unknown : String(cause?.message ?? cause));
    this.#root.inert = true;
    this.#showNotice();
    // Reaches the console, window.onerror and any monitoring tool that listens there.
    reportError(new Error(`Zindari: the application stopped ${activity}: ${detail}`, { cause }));
  }

  // The user sees no technical detail, which could contain private data.
  #showNotice() {
    const notice = document.createElement("div");
    notice.className = "zindari-crash";
    notice.setAttribute("role", "alert");
    const text = document.createElement("p");
    text.textContent = "This page stopped working. Reload it to continue.";
    const button = document.createElement("button");
    button.type = "button";
    button.textContent = "Reload";
    button.addEventListener("click", () => location.reload());
    notice.append(text, button);
    this.#root.before(notice);
  }
}
