# Dependencies

## Selected

| Dependency | Version | License | Used for | Shipped to users |
|---|---|---|---|---|
| Swift toolchain and standard library | 6.4.4 | Apache-2.0 with Runtime Library Exception | Everything | Yes, linked into Wasm |
| wasi-libc, in the Swift Wasm SDK | From the SDK | See [LICENSES.md](LICENSES.md) | C library | Yes, linked into Wasm |
| @playwright/test | 1.65.0 | Apache-2.0 | Browser tests | No |

There are no third-party Swift packages.

## Rejected for now

| Dependency | Reason | Revisit when |
|---|---|---|
| Swift Observation | Asynchronous, no cached derived values | It gains synchronous flushing and derived tracking |
| JavaScriptKit | Larger and slower to mount in our comparison; adds swift-syntax and a build plugin | Applications need general browser APIs |
| ElementaryUI | Brings its own component model and reactivity, so it would replace Zindari's core | As a comparison in benchmarks |
| swift-syntax | Adds minutes to the first build; models can be written by hand | The owner approves an optional macro package |
| SwiftLint, SwiftFormat | `swift format` ships with the toolchain | A needed rule is missing |
| Vite | A static build is enough today | Development server work starts |

## Approved, not added yet

Hummingbird 2 (Apache-2.0), for the server adapter only. It is added with its first use, and complete entries for it and
its packages are written then. See [SERVER_ARCHITECTURE.md](SERVER_ARCHITECTURE.md).

## Adding one

Record version, license, maturity, purpose, and why existing code or the standard library is insufficient.
Significant ones need a decision record.
