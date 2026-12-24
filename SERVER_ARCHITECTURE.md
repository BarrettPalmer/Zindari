# Server architecture

**Nothing is implemented.** This is the plan for Phase 3.

## Intended shape

- `ZindariServer` defines requests, responses, routes and middleware with no HTTP framework in its API.
- An adapter target connects it to an existing Swift server.
- Shared models live in a target used by both client and server. They conform to `Model` from
  ZindariModels, because `Codable` does not exist in Embedded Swift.
- Server code lives in its own target that the client cannot import.

## Foundation candidates

| | Hummingbird 2.29 | Vapor 5 beta |
|---|---|---|
| Status | Stable | Beta |
| Swift tools version | 6.2 | 6.4 |
| macOS in its manifest | 14 (availability macro) | 27 |

Recommendation: prototype on Hummingbird, because requiring a beta and macOS 27 would burden every
contributor. Decide in a record after the prototype.

## Open questions

- Does hydration work by adopting the server's nodes? Rendering HTML with today's components works in an experiment.
- Can routes be discovered by a SwiftPM build plugin without hurting incremental builds?
