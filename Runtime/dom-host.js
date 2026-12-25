// Decodes the command format defined in Sources/ZindariWeb/CommandBuffer.swift, and owns the DOM and its events.

const FORMAT_VERSION = 3;
export const EventKind = { press: 1, input: 2 };
const Opcode = { create: 1, setText: 2, append: 3, listen: 4, remove: 5, insertBefore: 6, setLabel: 7, setAddress: 8 };

const heading = (level) => () => document.createElement(`h${level}`);
const withClass = (tag, name) => () => {
  const element = document.createElement(tag);
  element.className = name;
  return element;
};
const factories = {
  1: heading(1), 2: heading(2), 3: heading(3), 4: heading(4), 5: heading(5), 6: heading(6),
  7: () => document.createElement("p"),
  8: () => {
    const button = document.createElement("button");
    button.type = "button";
    return button;
  },
  9: withClass("div", "zindari-vstack"),
  10: withClass("div", "zindari-hstack"),
  11: () => document.createTextNode(""),
  12: () => {
    const input = document.createElement("input");
    input.type = "text";
    return input;
  },
  13: () => document.createElement("a"),
};

export class DOMHost {
  #nodes = new Map();
  #ids = new WeakMap();
  #listeners = { [EventKind.press]: new Set(), [EventKind.input]: new Set() };
  #decoder = new TextDecoder();
  // The field in which an input method is composing text, and the text to show when it finishes.
  #composition = { field: undefined, text: undefined };
  #root;
  // Set only while an application takes over a page that the server rendered.
  hydration;
  stats = { commits: 0, dispatches: 0, mutations: 0 };

  constructor(root, { press, input }) {
    this.#root = root;
    this.#register(0, root);
    this.#forward("click", EventKind.press, (id) => press(id));
    this.#forward("input", EventKind.input, (id) => input(id, this.#nodes.get(id).value));
    this.#deferDuringComposition();
  }

  // Repeats an event that came before the application could answer it.
  replay(type, node) {
    if (node.isConnected) node.dispatchEvent(new Event(type, { bubbles: true }));
  }

  #deferDuringComposition() {
    this.#root.addEventListener("compositionstart", (event) => {
      this.#composition = { field: event.target, text: undefined };
    });
    this.#root.addEventListener("compositionend", () => {
      const { field, text } = this.#composition;
      this.#composition = { field: undefined, text: undefined };
      if (text !== undefined) this.#setText(field, text);
    });
  }

  get resources() {
    const listeners = Object.values(this.#listeners).reduce((total, ids) => total + ids.size, 0);
    return { nodes: this.#nodes.size, listeners };
  }

  #forward(type, kind, deliver) {
    this.#root.addEventListener(type, (event) => {
      const id = this.#listeningAncestor(event.target, kind);
      if (id === undefined) return;
      this.stats.dispatches += 1;
      deliver(id);
    });
  }

  apply(buffer, address, length) {
    this.stats.commits += 1;
    const view = new DataView(buffer, address, length);
    if (view.getUint8(0) !== FORMAT_VERSION) throw new Error("Zindari: runtime and application versions differ");
    let offset = 1;
    while (offset < length) {
      const opcode = view.getUint8(offset);
      const id = view.getUint32(offset + 1, true);
      offset = this.#execute(opcode, id, view, offset + 5);
    }
  }

  #execute(opcode, id, view, offset) {
    switch (opcode) {
      case Opcode.create:
        this.#register(id, this.#makeNode(id, view.getUint8(offset)));
        return offset + 1;
      case Opcode.setText:
      case Opcode.setLabel:
      case Opcode.setAddress: {
        const size = view.getUint32(offset, true);
        const text = this.#decoder.decode(new Uint8Array(view.buffer, view.byteOffset + offset + 4, size));
        this.#change(opcode, this.#nodes.get(id), text);
        return offset + 4 + size;
      }
      case Opcode.append:
        this.#insert(id, view.getUint32(offset, true), null);
        return offset + 4;
      case Opcode.insertBefore:
        this.#insert(id, view.getUint32(offset, true), view.getUint32(offset + 4, true));
        return offset + 8;
      case Opcode.listen:
        this.#listeners[view.getUint8(offset)].add(id);
        return offset + 1;
      case Opcode.remove:
        this.#remove(id);
        return offset;
      default:
        throw new Error(`Zindari: unknown opcode ${opcode}`);
    }
  }

  #makeNode(id, kind) {
    return this.hydration?.adopt(id, kind) ?? factories[kind]();
  }

  #register(id, node) {
    this.#nodes.set(id, node);
    this.#ids.set(node, id);
  }

  #change(opcode, node, text) {
    if (opcode === Opcode.setText) return this.#setText(node, text);
    if (opcode === Opcode.setLabel) return this.#setLabel(node, text);
    if (this.hydration?.keepsAttribute(node, "href", text)) return;
    node.setAttribute("href", text);
    this.stats.mutations += 1;
  }

  #setText(node, text) {
    if (this.hydration?.keepsText(node, text)) return;
    if (node instanceof HTMLInputElement) return this.#setFieldText(node, text);
    node.textContent = text;
    this.stats.mutations += 1;
  }

  #setFieldText(field, text) {
    // Changing the field now would cancel the composition.
    if (field === this.#composition.field) {
      this.#composition.text = text;
      return;
    }
    // After typing, the field already shows this text. Writing it again would move the cursor.
    if (field.value === text) return;
    const cursor = field.selectionStart;
    field.value = text;
    if (field === document.activeElement) field.setSelectionRange(cursor, cursor);
    this.stats.mutations += 1;
  }

  #setLabel(node, text) {
    if (this.hydration?.keepsAttribute(node, "aria-label", text)) return;
    node.setAttribute("aria-label", text);
    node.setAttribute("placeholder", text);
    this.stats.mutations += 1;
  }

  #insert(id, parent, sibling) {
    const node = this.#nodes.get(id);
    const place = [this.#nodes.get(parent), sibling === null ? null : this.#nodes.get(sibling)];
    if (this.hydration) return this.hydration.insert(node, ...place);
    const focused = document.activeElement;
    place[0].insertBefore(node, place[1]);
    // Moving an element takes the focus away from it.
    if (focused !== document.activeElement && node.contains(focused)) focused.focus({ preventScroll: true });
    this.stats.mutations += 1;
  }

  #remove(id) {
    const node = this.#nodes.get(id);
    for (const inside of this.hydration?.remove(node) ?? nodesInside(node)) {
      const insideID = this.#ids.get(inside);
      this.#nodes.delete(insideID);
      for (const listeners of Object.values(this.#listeners)) listeners.delete(insideID);
    }
    node.remove();
    this.stats.mutations += 1;
  }

  #listeningAncestor(target, kind) {
    for (let node = target; node && node !== this.#root; node = node.parentNode) {
      const id = this.#ids.get(node);
      if (this.#listeners[kind].has(id)) return id;
    }
    return undefined;
  }
}

// Elements, and the text nodes or comments that mark positions.
function* nodesInside(node) {
  const walker = document.createTreeWalker(node);
  for (let inside = node; inside; inside = walker.nextNode()) yield inside;
}
