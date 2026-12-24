# Research

Overview of the first survey. The comparative analysis, with sources and recommendations, is in
[docs/research](docs/research/README.md) and takes precedence.

Verified 2026-12-23 against repositories, registries, official documentation or local experiments.
Upstream concepts are summarized in our own words; no upstream source was copied.

## Reference projects

| Project | Release | License | Concept taken |
|---|---|---|---|
| nuxt/nuxt | 4.7.1 | MIT | File routes, auto-discovery, layouts, middleware, plugins |
| vuejs/core | 3.5.48 | MIT | Setup function that runs once per component |
| solidjs/solid | 2.0.6 | MIT | Fine-grained signals, ownership, no virtual DOM |
| react/react (moved from facebook/react) | 19.3.1 | MIT | Composition, error boundaries |
| vercel/next.js | 16.5.3 | MIT | Rendering modes, streaming |
| nitrojs/nitro | 3.0 dated builds | MIT | Server presets, storage adapters |
| vitejs/vite | 8.4.5 | MIT | Development server, build orchestration |
| flutter/flutter | 3.50.4 | BSD-3-Clause | Renderer abstraction |

The concept column is background knowledge, not something this research tested.

## Swift platform

| Project | Release | License | Finding |
|---|---|---|---|
| Swift | 6.4.4 | Apache-2.0 | swift.org publishes Wasm, Android and static Linux SDKs for this release |
| swift-syntax | 604.0.0 | Apache-2.0 | Needed once we write macros |
| swift-nio | 2.106.1 | Apache-2.0 | Foundation of both server candidates |
| Vapor | 5.0.0-beta.7 | MIT | Version 5 is a beta; its manifest requires tools 6.4 and macOS 27 |
| Hummingbird | 2.29.0 | Apache-2.0 | Stable release; tools 6.2 |
| JavaScriptKit | 0.65.0 | MIT | Active, pre-1.0; measured in the comparison; depends on swift-syntax; its typed BridgeJS is labelled experimental |
| ElementaryUI | 0.10.0 | Apache-2.0 | Closest existing project; calls itself early; uses experimental compiler features |
| WasmKit | 0.5.1 | MIT | Command-line Wasm runtime, included in the toolchain |

### WebAssembly

The official SDK contains a full and an Embedded variant. Zindari builds with both. Swift.org still calls
Embedded Swift experimental. Sizes are in [BENCHMARKS.md](BENCHMARKS.md).

Zindari pins a swift.org toolchain in `.swift-version` so that the compiler and the SDK come from the same
release. The Swift bundled with Xcode was not tried with the SDK.

### Android, Windows, Linux

- Android: the first official SDK release shipped with Swift 6.3. It compiles Swift; a user interface still
  needs a bridge to Jetpack Compose, for example through swift-java. Not tried here.
- Windows: the toolchain is official. `thebrowsercompany/swift-winui` is **archived**, and we have not found a
  maintained replacement.
- Linux: the toolchain is official. No GTK binding has been evaluated.
- `moreSwift/swift-cross-ui` (MIT, active) and `skiptools/skip` (Apache-2.0, active) are worth studying
  before Phase 6.

## Experiment: Swift Observation

A local program using `withObservationTracking` on Swift 6.4 showed:

| Question | Result |
|---|---|
| Two writes after one registration | `onChange` fires once; observers must register again |
| Value visible inside `onChange` | The old value |
| Three reads of an unchanged computed property | Three evaluations; no caching |
| Writing an equal value | No notification |

This describes the original function only. Swift 6.4 adds continuous and `didSet` tracking, which we tested
separately; see the reactivity analysis and
decision 0001.

## Sources

- <https://www.swift.org/documentation/articles/wasm-getting-started.html>
- <https://www.swift.org/api/v1/install/releases.json>
- <https://github.com/swiftlang/swift-evolution/blob/main/proposals/0475-observed.md>
- <https://github.com/swiftlang/swift-evolution/blob/main/proposals/0495-cdecl.md>
- <https://unpkg.com/solid-js@2.0.6/CHEATSHEET.md>
- The GitHub repositories named above
