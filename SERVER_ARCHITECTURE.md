# Server architecture

The server core and the Hummingbird adapter exist. So do typed endpoints, rendered pages, middleware and
sessions. So do a PostgreSQL adapter and
a Linux container.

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
- Errors that an endpoint declares travel with a content type of their own. The browser decodes nothing else as a declared
  error, so the answer of a proxy or another program cannot pass for one.
- An error that an effect throws gives status 500. A programming error, such as a repeated key in a list, stops the whole
  server, as everywhere in Swift.
- `SiteFiles` serves a web build from memory, so no path can reach another file. `build-web.sh` writes
  a `.gz` beside each file that it makes smaller, and browsers that accept gzip get that. Each file has an ETag, so a
  browser asks on every visit but loads only what changed.
- `Middleware` surrounds every request, files included. The list of the application shows the order. Later steps never throw:
  a middleware always gets a response. `request[User.self] = user` passes a value on.
- Requests from other websites that could change something get status 403, whatever the application does. The check uses
  `Sec-Fetch-Site`, then `Origin`. A proxy must therefore pass on the `Host` header, or its address must be in
  `trustedOrigins`. GET handlers must never change anything, because they are not checked.
- `Middleware.sessions(in:)` gives requests a `session`. `logIn(as:)` starts one after the application has checked the user;
  Zindari has no password check. `LoginCodes` lets people log in with a code sent by email. The store is asked only when a handler needs the user. A session has a fixed lifetime.
- `Middleware.limit(_:per:)` refuses a client that sends too much with status 429 and `Retry-After`. The client is the
  address of the connection, and for IPv6 its network of 64 bits. Requests without a known address share one limit.
  Behind a proxy, all users share one limit unless the application gives the number of trusted `proxies`. The client then
  comes from `X-Forwarded-For`, so each proxy must append to it, and the server must not be reachable around them. Counts
  live in the memory of each process: with several servers a client may send that many times more, and a restart
  forgets them. Requests from other websites count too, unless `where` leaves them out as the Orders example does.
- `logOutEverywhere()` ends every session of the user, `logOutElsewhere()` every other one. Every session saved before the
  call began is gone when it returns. A login that overlaps the call may remain, and a request that already knows its user
  finishes as that user. Login codes that were sent stay valid, so whoever still reads the user's email can log in again.
- `LoginCodes` never asks whether an address belongs to a user, so its answers do not tell. It sends through an `EmailSender`.
  There is no adapter for a provider yet; the Orders example writes codes to its log and starts only with
  `EMAIL_DELIVERY=log`, which is for development only.
- A request that takes longer than 30 seconds is cancelled and gets status 503, also when the client sends slowly. Code
  that ignores cancellation still delays the answer. The connection closes, so a client that is
  still sending may not see the answer. Sending the response is not limited.
- On SIGTERM, the server finishes requests in progress and stops. Silent connections close after 60 seconds.

## Databases

There is no general query interface. An application declares the protocol it needs, such as `OrderStore` in
`Examples/Orders`, and implements it with a database. Handlers know only the protocol, and one set of tests runs against the
in-memory and the PostgreSQL implementation.

- `ZindariPostgres` provides shared connections, transactions, migrations and `PostgresSessionStore`.
- PostgreSQL stops queries after 20 seconds. The driver does not stop a query when its request is cancelled, so without
  this limit a slow query would outlast the time limit of the request.
- A wrong address or password stops the server when it starts.

## Deployment

`Examples/Orders/Dockerfile` builds the browser part and the server on Linux. The image contains no compiler, runs without
root, and takes its settings from the environment. `compose.yaml` adds a database for trying it on one computer.

**On a Mac**, Hummingbird 2.29 needs the Foundation of Xcode 27. With Xcode 26, the adapter does not compile.

**Not there yet:** a limit on the number of connections, a limit on how slowly a client may read or send headers, HTTPS, and
compression of answers from handlers. Put a proxy in front. In the Orders example, each client may ask for 20 codes and
try 60 an hour (`LOGIN_CODES_PER_HOUR`, `LOGIN_ATTEMPTS_PER_HOUR`); set `TRUSTED_PROXIES` to the number of proxies.
Somebody can still use up the hourly codes of one address, and somebody with many addresses can still ask for many.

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
The first database adapter is PostgreSQL. Routes are Swift values; pages are discovered
from a folder, see [Public API](PUBLIC_API.md).

