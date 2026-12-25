# Rendering

A component's `body` runs once and returns an `Element` tree. `Mounter` walks it, creates nodes through a
`RenderHost`, and attaches one effect to each reactive text. There is no virtual DOM. Only dynamic content compares
anything, and it compares keys.

## Portable contract

A host creates nodes, sets text, labels and addresses, inserts or moves, listens, removes and commits. The mounter chooses node identifiers,
so hosts never have to return a value. Hosts must display text literally.

| `NodeKind` | Web |
|---|---|
| `text` | `p` |
| `heading(level)` | `h1`–`h6` |
| `button` | `button type="button"` |
| `textField` | `input type="text"`, labelled with `aria-label` |
| `link` | `a` |
| `stack(vertical / horizontal)` | `div` with a flexbox class |
| `anchor` | Empty text node |

## Web command format, version 3

The first byte is the version. Each command is an opcode byte, a node identifier (`UInt32`, little endian) and
a payload.

| Opcode | Command | Payload |
|--:|---|---|
| 1 | create | kind byte |
| 2 | set text | `UInt32` byte count, UTF-8 |
| 3 | append | parent identifier |
| 4 | listen | event byte |
| 5 | remove | none |
| 6 | insert before | parent identifier, sibling identifier |
| 7 | set label | like set text |
| 8 | set address | the path, like set text |

`CommandBuffer.swift` and `dom-host.js` must change together. The runtime refuses other versions.

## Events

One listener per event type on the root finds the nearest registered ancestor. For text input, the runtime writes UTF-8
into memory from `zindari_allocate` and calls `zindari_input`, which frees it. While an input
method composes text, the runtime does not write to that field; it applies the last text afterwards.

## Pages and history

`navigation.js` passes a click on a link to `zindari_navigate`. If the application shows pages, the runtime adds a history
entry, scrolls to the top and moves the focus to the first `h1`. Otherwise the browser loads the address. Clicks with a
modifier key always stay with the browser.

Opening or reloading an address such as `/orders/42` needs a server that answers it with the application's page. The
page template uses relative file names, so that server must also provide absolute ones. There are no page titles, query
values, links to other sites, or navigation from code yet.

## Crashes

An error during any entry into Swift ends the application, shows a notice and raises one error. See
decision 0007.

## Conditional content and lists

`if` inside a builder does not compile. Because `body` runs once, it would look reactive without being so.
`Show` and `ForEach` own a region of the tree instead. See decision 0008.

## Server rendering and hydration

`Response(title:data:page:)` mounts the page with a host that writes HTML. Each element carries its node number in `data-z`,
and an anchor is a comment. The page's data follows as JSON. The browser mounts the same page from the same data, and
`Runtime/hydration.js` looks up each new node by its number instead of creating it. Afterwards it compares the order of the
nodes and repairs differences, so a page that differs ends up right, but the user may see it change.

- Text typed before the start is kept, unless the field has another label in the browser.
- Presses of buttons are repeated once the application runs. Presses before the runtime file has loaded are lost; links
  work from the beginning.
- Dates, random values and time zones differ between server and browser. Put such values into the data.
- `globalThis.zindari.hydration` counts what was adopted and repaired. Nothing reports differences by itself yet.
- Adopting 1,000 rows took 14% longer than creating them in the prototype. Content appears earlier; the application does
  not start sooner.
