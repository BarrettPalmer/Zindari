# Dependencies

## Selected

| Dependency | Version | License | Used for | Shipped to users |
|---|---|---|---|---|
| Swift toolchain and standard library | 6.4.4 | Apache-2.0 with Runtime Library Exception | Everything | Yes, linked into Wasm |
| wasi-libc, in the Swift Wasm SDK | From the SDK | See [LICENSES.md](LICENSES.md) | C library | Yes, linked into Wasm |
| @playwright/test | 1.65.0 | Apache-2.0 | Browser tests | No |
| hummingbird | 2.29.0 | Apache-2.0 | HTTP server in the `ZindariHummingbird` adapter. Swift has no server of its own, and HTTP handling is security-critical | No, servers only |

The main package has no third-party Swift packages, so browser applications never download one.

### Brought by Hummingbird

All are Apache-2.0, some with the Runtime Library Exception. `Adapters/ZindariHummingbird/Package.resolved` pins exact versions.
swift-nio-ssl and swift-crypto contain BoringSSL, which has its own license terms.

async-http-client, swift-algorithms, swift-asn1, swift-async-algorithms, swift-atomics, swift-certificates,
swift-collections, swift-configuration, swift-crypto, swift-distributed-tracing, swift-http-structured-headers,
swift-http-types, swift-log, swift-metrics, swift-nio, swift-nio-extras, swift-nio-http2, swift-nio-ssl,
swift-nio-transport-services, swift-numerics, swift-service-context, swift-service-lifecycle, swift-system.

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
