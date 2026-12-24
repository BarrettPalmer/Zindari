# Rendering

A component's `body` runs once and returns an `Element` tree. `Mounter` walks it, creates nodes through a
`RenderHost`, and attaches one effect to each reactive text. There is no virtual DOM. Only dynamic content compares
anything, and it compares keys.

## Portable contract

A host creates nodes, sets text and labels, inserts or moves, listens, removes and commits. The mounter chooses node identifiers,
so hosts never have to return a value. Hosts must display text literally.

| `NodeKind` | Web |
|---|---|
| `text` | `p` |
| `heading(level)` | `h1`–`h6` |
| `button` | `button type="button"` |
| `textField` | `input type="text"`, labelled with `aria-label` |
| `stack(vertical / horizontal)` | `div` with a flexbox class |
| `anchor` | Empty text node |

## Web command format, version 2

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

`CommandBuffer.swift` and `dom-host.js` must change together. The runtime refuses other versions.

## Events

One listener per event type on the root finds the nearest registered ancestor. For text input, the runtime writes UTF-8
into memory from `zindari_allocate` and calls `zindari_input`, which frees it. While an input
method composes text, the runtime does not write to that field; it applies the last text afterwards.

## Crashes

An error during any entry into Swift ends the application, shows a notice and raises one error. See
decision 0007.

## Conditional content and lists

`if` inside a builder does not compile. Because `body` runs once, it would look reactive without being so.
`Show` and `ForEach` own a region of the tree instead. See decision 0008.

## Server rendering and hydration

Not implemented. `Element` contains no browser types, so an HTML-writing host is plausible. Node identifiers
are assigned in mount order and could serve hydration. Both statements are design intent, not results.
