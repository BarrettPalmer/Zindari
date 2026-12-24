# Zindari

A Swift framework for building web applications, with native platforms and a server as later goals. It aims for
conventions like Nuxt's and fine-grained updates like SolidJS's, written in Swift with a syntax close to SwiftUI.

**Status: early prototype. It is not ready for applications, and the source code is not in this repository yet.**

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

`body` runs once. Afterwards only the closures that read a changed value run again. The application is compiled to
WebAssembly, and its author writes no JavaScript.

## What the prototype does

- Signals, computed values, effects, batching and cleanup, independent of any platform.
- `Text`, `Heading`, `Button`, `TextField`, `VStack` and `HStack`.
- Conditional content with `Show`, and keyed lists with `ForEach`.
- JSON models that work without Foundation.
- Crash detection in the browser.

Browser behaviour is tested in Chrome and WebKit.

## What it does not do yet

Routing, a server, server-side rendering, authentication, forms beyond text fields, a command line tool and native
renderers do not exist yet. In our benchmarks Zindari is currently slower than SolidJS.

## License

No license has been chosen.
