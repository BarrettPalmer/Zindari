# Server architecture

The server core and the Hummingbird adapter exist. So do typed endpoints and pages rendered on the server. Sessions
and databases do not.

## What exists

```swift
let application = ServerApplication([
    Handler(.get, Route("/orders/{id}", Int64.self)) { request, id in Response(text: "Order \(id)") },
]) { error, request in
    log("\(request.id) \(error)")
}
try await application.serve(port: 8080)
```

- `ServerApplication` in `ZindariServer` answers requests without knowing the server. Tests call `respond(to:)` directly.
- `serve(host:port:)` comes from `ZindariHummingbird`, a package of its own in `Adapters`.
- A thrown `RequestError` reaches the client. Every other error is passed to `onError`, and the client sees only status
  500 and the request's identifier.
- Request content is read with a limit. Response content can be streamed.
- Unknown addresses give 404, other methods 405 with `Allow`, and HEAD works for every GET handler.
- A `Handler` for an `Endpoint` reads the request's JSON into a model and requires the type `application/json`.
- `Response(title:at:data:page:)` renders a page. It needs the files of the web build at `/`. Handlers load the data first,
  because rendering cannot wait. Components get `EndpointClient.inactive`, which sends nothing.
- An error that an effect throws gives status 500. A programming error, such as a repeated key in a list, stops the whole
  server, as everywhere in Swift.
- `SiteFiles` serves a web build from memory, so no path can reach another file. It has no compression and no ETag, so
  browsers load files again each time.
- On SIGTERM, the server finishes requests in progress and stops. Silent connections close after 60 seconds.

**On a Mac**, Hummingbird 2.29 needs the Foundation of Xcode 27. With Xcode 26, the adapter does not compile.

**Not there yet:** a limit for the total time of a request, which a client that sends very slowly could abuse, a limit on
the number of connections, HTTPS, compression, and middleware. Put a proxy in front.

## Intended shape

- `ZindariServer` defines requests, responses, routes and middleware with no HTTP framework in its API.
- An adapter target connects it to an existing Swift server.
- Shared models live in a target used by both client and server. They conform to `Model` from
  ZindariModels, because `Codable` does not exist in Embedded Swift.
- Server code lives in its own target that the client cannot import.

## Foundation

| | Hummingbird 2.29 | Vapor 5 beta |
|---|---|---|
| Status | Stable | Beta |
| Swift tools version | 6.2 | 6.4 |
| macOS in its manifest | 14 (availability macro) | 27 |

**Decided on 2026-12-24: Hummingbird, behind an adapter.** Requiring a beta and macOS 27 would burden every contributor.
The first database adapter is PostgreSQL. Routes start as Swift values; pages discovered from folders come later.

## Open questions

- Can routes be discovered by a SwiftPM build plugin without hurting incremental builds?
