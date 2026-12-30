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
- Typed routes, links and pages with browser history. Pages are discovered from a folder.
- Typed endpoints: one description, a Swift handler on the server and a reactive request in the browser.
  An endpoint can declare its errors, which arrive as typed values.
- Pages rendered on the server, which the browser takes over without rebuilding them.
- Sessions, which a user can end on every device, middleware, time limits, and protection against requests from other websites.
- Login with one-time codes sent by email. An adapter for a real email provider does not exist yet.
- A PostgreSQL adapter with transactions, migrations and stored sessions. Application logic does not depend on it.
- Compressed web files, which browsers load again only after a change.
- A Linux container with the server and the web files.
- A development server that rebuilds, reloads the page and shows build errors in it.
- Browser rendering through WebAssembly, tested in Chrome, Firefox and WebKit.

There is no password check, file storage or email provider yet, and the CLI and native renderers do **not** exist. The server
needs a proxy in front that provides HTTPS.
In our benchmarks Zindari is currently slower than SolidJS.

## Try it

Install the swift.org toolchain named in `.swift-version` and its WebAssembly SDK from <https://www.swift.org/install>.
macOS on Apple silicon is the only development system tested so far. On a Mac, the server also needs Xcode 27, and the
database tests need Docker. Then:

```sh
Scripts/check.sh                                # standards, hooks, API, native tests
Scripts/build-web.sh Examples/Tasks Tasks       # writes Examples/Tasks/dist/Tasks-embedded
node Tests/Browser/server.js
# open http://127.0.0.1:4173/Examples/Tasks/dist/Tasks-embedded/index.html
```

To start an application of your own, name a folder outside this repository. It refers to this checkout, because Zindari is
not published. Its README shows how to build, test and run it:

```sh
node Scripts/create.mjs ../MyApp                # add --server for one with a Swift server
```

To work on an application, let it rebuild and reload after each change:

```sh
node Scripts/dev.mjs Examples/Tasks Tasks
# with a server; the terminal then shows the codes for logging in:
EMAIL_DELIVERY=log node Scripts/dev.mjs Examples/Orders OrdersClient OrdersServer
```

A complete application with a server, a database and pages rendered on the server runs with Docker alone:

```sh
docker compose --file Examples/Orders/compose.yaml up --build
# open http://127.0.0.1:8080 and log in with any email address; the output shows the code
```

## Documentation

[Vision](VISION.md) · [Architecture](ARCHITECTURE.md) · [Public API](PUBLIC_API.md) ·
[Reactivity](REACTIVITY.md) · [Rendering](RENDERING.md) · [Build system](BUILD_SYSTEM.md) ·
[Server](SERVER_ARCHITECTURE.md) · [Research](RESEARCH.md) · [Benchmarks](BENCHMARKS.md) ·
[Security](SECURITY.md) · [Coding standards](CODING_STANDARDS.md) · [Dependencies](DEPENDENCIES.md) ·
[Licenses](LICENSES.md) · [Decisions](docs/decisions/README.md)

## License

No license has been chosen. See [LICENSES.md](LICENSES.md).
