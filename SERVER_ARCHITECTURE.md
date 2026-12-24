# Server architecture

**Nothing is implemented.** This is the plan for Phase 3.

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

- Does hydration hold in the product? A prototype adopts the server's nodes in Chrome, Firefox and WebKit.
- Can routes be discovered by a SwiftPM build plugin without hurting incremental builds?
