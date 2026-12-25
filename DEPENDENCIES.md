# Dependencies

## Selected

| Dependency | Version | License | Used for | Shipped to users |
|---|---|---|---|---|
| Swift toolchain and standard library | 6.4.4 | Apache-2.0 with Runtime Library Exception | Everything | Yes, linked into Wasm |
| wasi-libc, in the Swift Wasm SDK | From the SDK | See [LICENSES.md](LICENSES.md) | C library | Yes, linked into Wasm |
| @playwright/test | 1.65.0 | Apache-2.0 | Browser tests | No |
| hummingbird | 2.29.0 | Apache-2.0 | HTTP server in the `ZindariHummingbird` adapter. Swift has no server of its own, and HTTP handling is security-critical | No, servers only |
| postgres-nio | 1.33.3 | MIT | PostgreSQL driver in the `ZindariPostgres` adapter. Swift has none of its own, and writing the protocol and its authentication is security-critical | No, servers only |

The main package has no third-party Swift packages, so browser applications never download one.

### Brought by Hummingbird

All are Apache-2.0, some with the Runtime Library Exception. `Adapters/ZindariHummingbird/Package.resolved` pins exact versions.
swift-nio-ssl and swift-crypto contain BoringSSL, which has its own license terms.

async-http-client, swift-algorithms, swift-asn1, swift-async-algorithms, swift-atomics, swift-certificates,
swift-collections, swift-configuration, swift-crypto, swift-distributed-tracing, swift-http-structured-headers,
swift-http-types, swift-log, swift-metrics, swift-nio, swift-nio-extras, swift-nio-http2, swift-nio-ssl,
swift-nio-transport-services, swift-numerics, swift-service-context, swift-service-lifecycle, swift-system.

### Brought by postgres-nio

swift-asn1, swift-async-algorithms, swift-atomics, swift-collections, swift-crypto, swift-log, swift-metrics, swift-nio,
swift-nio-ssl, swift-nio-transport-services, swift-service-lifecycle, swift-system. Hummingbird brings all of them too, so a
server with both adapters gets one more package. `Adapters/ZindariPostgres/Package.resolved` pins exact versions.

### Images

| Image | Used for |
|---|---|
| swift 6.4.4-noble | Checks on Linux, and building the container of `Examples/Orders` |
| ubuntu 24.04 | Base of that container |
| postgres 18-alpine | Tests, and the example's database |

All are pinned by digest, so security updates need a deliberate change.

## Rejected for now

| Dependency | Reason | Revisit when |
|---|---|---|
| Swift Observation | Asynchronous, no cached derived values | It gains synchronous flushing and derived tracking |
| JavaScriptKit | Larger and slower to mount in our comparison; adds swift-syntax and a build plugin | Applications need general browser APIs |
| ElementaryUI | Brings its own component model and reactivity, so it would replace Zindari's core | As a comparison in benchmarks |
| swift-syntax | Adds minutes to the first build; models can be written by hand | The owner approves an optional macro package |
| SwiftLint, SwiftFormat | `swift format` ships with the toolchain | A needed rule is missing |
| Vite | A static build is enough today | Development server work starts |

## Adding one

Record version, license, maturity, purpose, and why existing code or the standard library is insufficient.
Significant ones need a decision record.
