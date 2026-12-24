// Shows another page of the application without loading a new document. `navigate` receives a path and returns true if
// the application shows it. If it returns false, the browser follows the link as usual. Undefined means that the
// application stopped; the notice about that must stay visible.
export function connectNavigation(root, navigate) {
  root.addEventListener("click", (event) => {
    const link = event.target.closest("a");
    const opensElsewhere = event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey;
    if (!link || opensElsewhere) return;
    const isShown = navigate(link.pathname);
    if (isShown === false) return;
    event.preventDefault();
    if (!isShown) return;
    if (link.pathname !== location.pathname) history.pushState(null, "", link.pathname);
    scrollTo(0, 0);
    focusPage(root);
  });
  addEventListener("popstate", () => navigate(location.pathname));
}

// As after loading a document, keyboards and screen readers continue at the start of the page.
function focusPage(root) {
  const target = root.querySelector("h1") ?? root;
  target.tabIndex = -1;
  target.focus({ preventScroll: true });
}
