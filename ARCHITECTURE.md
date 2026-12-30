# Architecture

```
ZindariSignals          reactive engine; imports nothing
ZindariRouter           addresses, routes and endpoint descriptions; imports ZindariModels
     ▲
ZindariUI               components, elements, Mounter, RenderHost protocol
     ▲
ZindariNetworking       requests to endpoints and their state, beside ZindariUI
     ▲
ZindariWeb              encodes render operations and sends requests in the browser
     │  CZindariWebBridge   the C functions between Swift and JavaScript
     ▼
Runtime/                 decodes operations, owns the DOM, events and history, reports crashes

ZindariModels           JSON models for client and server; imports nothing

ZindariServer           requests, handlers, sessions and rendered pages; imports ZindariUI, ZindariRouter and ZindariModels
     ▲
ZindariHummingbird      runs a server application; a package of its own in Adapters/
ZindariPostgres         PostgreSQL connections and sessions; a package of its own in Adapters/

ZindariPages            build plugin that lists an application's pages; never part of the application
```

Swift modules depend only on the ones above them. The allow list is the module table in
[CODING_STANDARDS.md](CODING_STANDARDS.md#modules). `Scripts/check.sh` fails on any other import, including Foundation
and platform frameworks.

## Update path

1. The browser calls `zindari_dispatch(node, event)`.
2. `Mounter` runs the button's action, or writes entered text to its signal, inside a batch.
3. Changed signals mark dependents stale. When the batch ends, affected effects run in creation order.
4. Each effect asks the host to update one node. `WebHost` encodes the request into a byte buffer.
5. One call, `commit`, hands the buffer to JavaScript, which applies it.

An event therefore costs two boundary crossings, however many nodes change.

A request leaves through `request` and its response enters through `zindari_respond`. The response changes the request's
state inside a batch, and steps 3 to 5 follow.

## Rules

- `ZindariUI` never names a platform concept. Hosts map `NodeKind` to their own controls.
- A reactive graph lives in one concurrency domain. Its types are not `Sendable`, so the compiler
  enforces this. There is no global runtime.
- All modules must compile for Embedded Swift.
- Text is data. No API interprets a string as markup.

## Modules

Created only when code needs them. The proposed list was evaluated as follows:

| Proposed | Verdict |
|---|---|
| ZindariCore | Not needed; it would have no clear responsibility |
| ZindariSignals, ZindariRouter, ZindariUI, ZindariWeb, ZindariModels, ZindariNetworking, ZindariServer | Exist |
| ZindariState | Start inside ZindariSignals; split only if stores need their own dependencies |
| ZindariCLI, ZindariBuild | Phase 3–4 |
| ZindariMacros | Only when a macro removes real boilerplate; adds swift-syntax |
| ZindariStorage, ZindariSecurity | Part of ZindariServer until a second consumer exists |
| ZindariDevTools | After the development server |
| ZindariRendererApple, Android, Windows, Linux | Phase 6, one at a time |

## Application structure

The proposed `Pages/`, `Components/`, `Server/` layout is plausible but **not validated**. Client and server
code must be separate SwiftPM targets to keep secrets out of the client; `Examples/Orders` shows the arrangement, and
`Scripts/build-web.sh` refuses a web build that contains ZindariServer. The likely design is a generated
manifest that maps folders to targets, plus generated route registration. Phase 3 must prove this.
