# Public API

Everything is unstable before 1.0. Changes to this list must be deliberate and recorded in the pull request.

## ZindariSignals

| API | Behaviour |
|---|---|
| `Scope(runtime:)` | Owns reactive objects. Call `dispose()` on roots |
| `scope.signal(_:)`, `signal(_:isEqual:)` | Mutable value; read and write `.value`; `peek()` does not subscribe |
| `scope.computed(_:)`, `computed(isEqual:_:)` | Lazy cached value; must not write signals |
| `scope.effect(_:)` | Runs now and after each relevant change; may throw |
| `scope.scopedEffect(_:)` | Effect that receives a scope disposed before its next run |
| `scope.makeChild()`, `onCleanup(_:)`, `onError(_:)`, `dispose()`, `isDisposed` | Lifecycle |
| `runtime.batch(_:)`, `untracked(_:)` | Coalesce effects; read without subscribing |
| `runtime.metrics`, `resetMetrics()` | Counts of reads, writes, evaluations, effect runs |
| `runtime.onFailure`, `runtime.fail(_:)` | Report a programming error, then stop the program |
| `ReactiveError.runawayEffects(limit:)` | Reported when effects never settle |

## ZindariUI

| API | Behaviour |
|---|---|
| `Component` | One requirement, `body(in:)`, which runs once per mount |
| `Text`, `Heading`, `Button`, `VStack`, `HStack` | Portable primitives. A closure makes text reactive |
| `TextField(_:text:)` | Editable line of text, bound to a `Signal<String>` in both directions |
| `Show(when:content:otherwise:)` | Creates content when the condition becomes true and removes it, with its state, when false |
| `ForEach(_:id:content:)` | One row per item. The row receives a `Computed` item and keeps its state while its identifier stays |
| `KeyedElement`, `Element.dynamic` | The primitive behind both |
| `ElementBuilder` | Supports nested components and `for`. Rejects `if` and `switch` at compile time |
| `Element`, `TextContent`, `TextRole`, `StackAxis`, `HeadingLevel` | Interface description for renderers |
| `RenderHost`, `Mounter`, `NodeID`, `NodeKind`, `EventKind` | For renderer authors. `append` was replaced by `insert(_:into:before:)` |

## ZindariWeb

`WebApplication.run(_:)` mounts a component in the page. It is available only when compiling for WebAssembly.
`dispatchFromBrowser` and `inputFromBrowser` are public for linkage only; do not call them.

## ZindariModels

| API | Behaviour |
|---|---|
| `Model` | Converts to and from `JSONValue`. `Bool`, `Int`, `Int64`, `Double`, `String` and arrays conform |
| `ModelObject` | A model with named fields |
| `JSONValue(parsing:)`, `.bytes` | Strict reader and stable writer |
| `JSONObject` | Ordered fields; `read(_:)` and `write(_:as:)` |
| `JSONError` | Position of a syntax error, or the path of a wrong or missing field |

```swift
struct Note: ModelObject {
    let id: Int
    let text: String?

    init(from object: JSONObject) throws(JSONError) {
        id = try object.read("id")
        text = try object.read("text")
    }

    func write(to object: inout JSONObject) {
        object.write(id, as: "id")
        object.write(text, as: "text")
    }
}
```

## Under consideration

Nuxt-like shorthand, such as `@State var count = 0`, needs a macro or an ambient scope. The explicit `scope`
parameter is the baseline until one of those is shown to work in Embedded Swift.
