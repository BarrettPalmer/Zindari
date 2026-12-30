// Runs in each page during development. Reloads it after a build, and shows why a build failed.
// The build that this page shows. The address of this script names it.
const version = Number(new URL(import.meta.url).searchParams.get("version"));
let notice;

function show(text) {
  notice?.remove();
  notice = undefined;
  if (text === "") return;
  notice = document.createElement("pre");
  notice.setAttribute("role", "alert");
  notice.textContent = text;
  // Set from a script, because the content security policy of the page forbids style attributes.
  Object.assign(notice.style, {
    position: "fixed", inset: "auto 0 0 0", maxHeight: "60vh", overflow: "auto", margin: "0", padding: "16px",
    background: "#1d1d1f", color: "#ffffff", font: "13px/1.5 ui-monospace, monospace", whiteSpace: "pre-wrap", zIndex: "9999",
  });
  document.body.append(notice);
}

new EventSource("/zindari-development-events").onmessage = (event) => {
  const state = JSON.parse(event.data);
  if (state.version !== version) return location.reload();
  return show(state.problem);
};
