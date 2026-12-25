// Takes over the page that the server rendered. While the application mounts for the first time, each node it creates is
// looked up by its number instead. Changes to the order are collected, and `finish` applies those that are needed.
const tags = {
  1: "h1", 2: "h2", 3: "h3", 4: "h4", 5: "h5", 6: "h6", 7: "p", 8: "button", 9: "div", 10: "div", 12: "input", 13: "a",
};
const classes = { 9: "zindari-vstack", 10: "zindari-hstack" };
const ANCHOR = 11;
// Browsers drop line breaks from the value of a text field.
const fieldText = (text) => text.replace(/[\r\n]/g, "");

export class Hydration {
  #candidates = new Map();
  #adopted = new Set();
  #children = new Map();
  #parents = new Map();
  #relabelled = new Set();
  // Fields with text that the user typed before the application started.
  typed = new Set();
  report = { adopted: 0, created: 0, changed: 0, moved: 0, removed: 0 };

  constructor(root) {
    this.#children.set(root, []);
    const walker = document.createTreeWalker(root, NodeFilter.SHOW_ELEMENT | NodeFilter.SHOW_COMMENT);
    while (walker.nextNode()) {
      const node = walker.currentNode;
      const mark = node instanceof Comment ? /^z(\d+)$/.exec(node.data)?.[1] : node.dataset.z;
      if (mark !== undefined) this.#candidates.set(Number(mark), node);
    }
  }

  // Returns undefined if the server did not render this node.
  adopt(id, kind) {
    const node = this.#candidates.get(id);
    const fits = node && (kind === ANCHOR ? node instanceof Comment
      : node.localName === tags[kind] && node.className === (classes[kind] ?? ""));
    this.report[fits ? "adopted" : "created"] += 1;
    if (!fits) return undefined;
    this.#adopted.add(node);
    // Stays in the list even if the application puts nothing inside, so that `finish` removes what the server put there.
    if (kind in classes) this.#children.set(node, []);
    return node;
  }

  keepsText(node, text) {
    if (!this.#adopted.has(node)) return false;
    const isField = node instanceof HTMLInputElement;
    // Under another label, the text may have been meant for another field.
    if (isField && node.value !== fieldText(node.defaultValue) && !this.#relabelled.has(node)) {
      this.typed.add(node);
      return true;
    }
    return this.#keeps(isField ? node.value === fieldText(text) : node.textContent === text);
  }

  keepsAttribute(node, name, text) {
    if (!this.#adopted.has(node)) return false;
    const isSame = node.getAttribute(name) === text;
    if (!isSame && name === "aria-label") this.#relabelled.add(node);
    return this.#keeps(isSame);
  }

  #keeps(isSame) {
    if (!isSame) this.report.changed += 1;
    return isSame;
  }

  insert(node, parent, sibling) {
    this.#detach(node);
    if (!this.#children.has(parent)) this.#children.set(parent, []);
    const siblings = this.#children.get(parent);
    siblings.splice(sibling === null ? siblings.length : siblings.lastIndexOf(sibling), 0, node);
    this.#parents.set(node, parent);
  }

  // Returns the node and everything that the application put inside it.
  remove(node) {
    this.#detach(node);
    this.typed.delete(node);
    const inside = this.#children.get(node) ?? [];
    this.#children.delete(node);
    return [node, ...inside.flatMap((child) => this.remove(child))];
  }

  #detach(node) {
    const siblings = this.#children.get(this.#parents.get(node));
    if (siblings) siblings.splice(siblings.lastIndexOf(node), 1);
    this.#parents.delete(node);
  }

  // Brings the page into the expected order, and touches nothing that is already right.
  finish() {
    for (const [parent, expected] of this.#children) this.#arrange(parent, expected);
  }

  #arrange(parent, expected) {
    const wanted = new Set(expected);
    for (const node of [...parent.childNodes]) {
      if (wanted.has(node)) continue;
      node.remove();
      this.report.removed += 1;
    }
    let present = parent.firstChild;
    for (const node of expected) {
      if (node === present) {
        present = present.nextSibling;
      } else {
        parent.insertBefore(node, present);
        this.report.moved += 1;
      }
    }
  }
}
