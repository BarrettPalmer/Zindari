# Zindari

A full-stack Swift application framework with the conventions of Nuxt and fine-grained reactivity in the
spirit of SolidJS. **Status: proof of concept. Not ready for applications.**

```swift
import ZindariWeb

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
- A small component model: `Text`, `Heading`, `Button`, `TextField`, `VStack`, `HStack`, `Show`, `ForEach`.
- JSON models without Foundation, for browsers and servers.
- Crash detection in the browser.
- Typed routes, links and pages with browser history.
- Typed endpoints: one description, a Swift handler on the server and a reactive request in the browser.
- Pages rendered on the server, which the browser takes over without rebuilding them.
- Sessions, middleware, time limits, and protection against requests from other websites.
- Browser rendering through WebAssembly, tested in Chrome, Firefox and WebKit.

The server has no database adapter yet. The CLI, forms and native renderers do **not** exist yet.
In our benchmarks Zindari is currently slower than SolidJS.

## Try it

Install the swift.org toolchain named in `.swift-version` and its WebAssembly SDK from <https://www.swift.org/install>.
macOS on Apple silicon is the only development system tested so far. Then:

```sh
Scripts/check.sh                                # standards, hooks, API, native tests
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

## License

No license has been chosen. See [LICENSES.md](LICENSES.md).
