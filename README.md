# Vayro

A full-stack Swift application framework with the conventions of Nuxt and fine-grained reactivity in the
spirit of SolidJS. **Status: proof of concept. Not ready for applications.**

```swift
import VayroWeb

struct Counter: Component {
    func body(in scope: Scope) -> Element {
        let count = scope.signal(0)
        let doubled = scope.computed { count.value * 2 }

        VStack {
            Text { "\(count.value) doubled is \(doubled.value)" }
            Button("Add") { count.value += 1 }
        }
    }
}

@main
struct Main {
    static func main() { WebApplication.run(Counter()) }
}
```

`body` runs once. Afterwards only the closures that read a changed value run again.

## What works today

- A platform-independent reactive engine: signals, computed values, effects, batching, cleanup.
- A small component model: `Text`, `Heading`, `Button`, `VStack`, `HStack`.
- Browser rendering through WebAssembly, tested in Chrome and WebKit.

Routing, the server, the CLI, SSR, forms, conditional and keyed lists, and native renderers do **not**
exist yet. See [FEATURE_MATRIX.md](FEATURE_MATRIX.md) and [ROADMAP.md](ROADMAP.md).

## Try it

Set up the toolchain with [CONTRIBUTING.md](CONTRIBUTING.md), then:

```sh
Scripts/check.sh                                # format, architecture, native tests
Scripts/build-web.sh Examples/Tasks Tasks       # writes Examples/Tasks/dist/Tasks-embedded
node Tests/Browser/server.js
# open http://127.0.0.1:4173/Examples/Tasks/dist/Tasks-embedded/index.html
```

## Documentation

[Vision](VISION.md) · [Architecture](ARCHITECTURE.md) · [Public API](PUBLIC_API.md) ·
[Reactivity](REACTIVITY.md) · [Rendering](RENDERING.md) · [Build system](BUILD_SYSTEM.md) ·
[Server](SERVER_ARCHITECTURE.md) · [Research](RESEARCH.md) · [Benchmarks](BENCHMARKS.md) ·
[Security](SECURITY.md) · [Coding standards](CODING_STANDARDS.md) · [Dependencies](DEPENDENCIES.md) ·
[Licenses](LICENSES.md) · [Decisions](docs/decisions/README.md)
