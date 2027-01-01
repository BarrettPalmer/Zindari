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

## ZindariRouter

| API | Behaviour |
|---|---|
| `Route(_:)`, up to three value types | The form of an address. A pattern that does not fit its types stops the program |
| `route.address(…)` | Builds an address. Missing or wrong values do not compile |
| `route.values(in:)` | The values of an address, or `nil` if it belongs to another route |
| `Address(segments:)`, `Address(parsing:)`, `.path` | Escapes any text safely; rejects unclear paths |
| `RouteParameter` | A value that can be part of an address. `String`, `Int` and `Int64` conform |

```swift
let home = Route("/")
let order = Route("/orders/{id}", Int64.self)

struct Shop: Component {
    let address: Computed<Address?>

    func body(in scope: Scope) -> Element {
        Link("Order 42", to: order.address(42))
        Pages(at: address, [
            Page(home) { Text("Welcome") },
            Page(order) { id in Text("Order \(id)") },
        ]) {
            Text("Not found")
        }
    }
}

WebApplication.run { Shop(address: $0) }
```

### Pages from a folder

With the plugin `ZindariPages`, a target needs no list. Each Swift file below its folder `Pages` contains one page, which
names its own address. `/orders/recent` wins over `/orders/{id}`. Two pages with the same address do not compile.

```swift
// Pages/Orders/OrderPage.swift
struct OrderPage: Component {
    static let route = Route("/orders/{id}", Int64.self)
    let id: Int64
    // Optional. A type that the application declares, for what its pages share.
    let context: PageContext

    func body(in scope: Scope) -> Element { Text("Order \(id)") }
}

Pages(at: address, Page.discovered(context: context)) { Text("Not found") }
```

## Endpoints

| API | Module | Behaviour |
|---|---|---|
| `Endpoint(_:_:request:response:)`, `Method`, `Nothing` | ZindariRouter | One operation of a server, described once for both sides |
| `Handler(_:limit:respond:)`, `EndpointCall` | ZindariServer | Answers an endpoint. Content that does not fit is refused first |
| `EndpointClient`, `client.request(_:in:initial:)` | ZindariNetworking | Prepares requests; the scope cancels them |
| `request.send(…)`, `request.state` | ZindariNetworking | A newer GET replaces an older one. Other requests are never sent twice at once |
| `RequestState`, `RequestFailure` | ZindariNetworking | Idle, loading, loaded or failed, as a reactive value |
| `endpoint.failing(with:)`, `FailableEndpoint`, `EndpointError` | ZindariRouter, ZindariServer | Declares the errors of an endpoint. The handler throws the declared type (status 422), or `EndpointError(value, status:)` |
| `FailableRequest`, `request.declaredFailure` | ZindariNetworking | The declared error as a value. `state` is then `refused` with an empty message |
| `EndpointClient.inactive` | ZindariNetworking | For rendering on a server: sends nothing |
| `EndpointClient.browser` | ZindariWeb | Sends requests to the page's own website |
| `OutgoingRequest`, `IncomingResponse` | ZindariNetworking | For platforms and tests that provide `send` |

```swift
let createOrder = Endpoint(.post, Route("/api/orders"), request: NewOrder.self, response: Order.self)

// Server
Handler(createOrder) { call in try await store.add(call.input) }

// Component
let creation = client.request(createOrder, in: scope)
Button("Add order") { creation.send(NewOrder(title: title.value)) }
Show(when: { creation.state.isLoading }) { Text("Saving") }
```

An endpoint can declare its errors. Every other error still becomes status 500 with the request identifier.

```swift
let createOrder = Endpoint(.post, Route("/api/orders"), request: NewOrder.self, response: Order.self)
    .failing(with: OrderProblem.self)    // a `ModelObject` that is also an `Error`

// Server: throw OrderProblem(field: "title")
// Component: Show(when: { creation.declaredFailure != nil }) { … }
```

`Examples/Orders` is a complete application.

## ZindariUI

| API | Behaviour |
|---|---|
| `Component` | One requirement, `body(in:)`, which runs once per mount |
| `Text`, `Heading`, `Button`, `VStack`, `HStack` | Portable primitives. A closure makes text reactive |
| `TextField(_:text:)` | Editable line of text, bound to a `Signal<String>` in both directions |
| `Show(when:content:otherwise:)` | Creates content when the condition becomes true and removes it, with its state, when false |
| `ForEach(_:id:content:)` | One row per item. The row receives a `Computed` item and keeps its state while its identifier stays |
| `Link(_:to:)` | Leads to an address of the application |
| `Pages(at:_:otherwise:)`, `Page(_:content:)` | Shows the first page whose route fits. A new address starts its page again |
| `KeyedElement`, `Element.dynamic` | The primitive behind both |
| `ElementBuilder` | Supports nested components and `for`. Rejects `if` and `switch` at compile time |
| `Element`, `TextContent`, `TextRole`, `StackAxis`, `HeadingLevel` | Interface description for renderers |
| `mounter.update(_:)` | Applies changes that come from outside the interface |
| `RenderHost`, `Mounter`, `NodeID`, `NodeKind`, `EventKind` | For renderer authors. `append` was replaced by `insert(_:into:before:)`, and `setAddress(_:of:)` was added |

## ZindariWeb

`WebApplication.run(with:_:)` takes over a page that the server rendered. `InitialData.take()` in ZindariUI returns the
page's data once, because it is old when the user comes back.

`WebApplication.run(_:)` mounts a component in the page. With a closure, it also passes the current address, and links
show their page without loading a document. It is available only when compiling for WebAssembly.
`dispatchFromBrowser`, `inputFromBrowser`, `navigateFromBrowser` and `respondFromBrowser` are public for linkage only; do not call them.

## ZindariServer

| API | Behaviour |
|---|---|
| `ServerApplication(_:files:middleware:trustedOrigins:timeLimit:onError:)`, `respond(to:)` | Finds the first handler that fits, then a file, and always gives a response |
| `Middleware(_:)` | A step around every request |
| `Middleware.limit(_:per:proxies:where:)` | Refuses a client that sends too many requests, with status 429. Counts are kept in each process |
| `request[Value.self]` | A value that a middleware passes on |
| `Middleware.sessions(in:lifetime:isSecure:)`, `request.session` | Who is logged in: `user()`, `requireUser()`, `logIn(as:)`, `logOut()`, `logOutEverywhere()`, `logOutElsewhere()` |
| `SessionStore`, `MemorySessionStore` | Where sessions are kept. Identifiers are secrets; a permanent store keeps only their hash. `removeSessions(ofUser:except:)` ends those of one user. Pass `PostgresSessionStore.migrations` to `migrate(_:)` |
| `LoginCodes(in:sender:lifetime:compose:)` | Proves that somebody can read the email of an address. `send(to:)` returns an identifier for the browser; `confirm(_:id:address:)` returns once for the right code and otherwise throws status 422 |
| `LoginCodeStore`, `LoginCode`, `MemoryLoginCodeStore` | Where codes are kept. `ZindariPostgres` has `PostgresLoginCodeStore` |
| `EmailSender`, `EmailMessage`, `EmailAddress`, `RecordingEmailSender` | One message to one person. Recipient and subject cannot add headers; HTML is sent as it is |
| `SiteFiles` | The files of a website, kept in memory. `name.gz` is sent as the compressed form of `name`. Browsers load unchanged files only once |
| `Handler(_:_:respond:)` | Answers one `Method` on one `Route`, with typed values |
| `Request`, `RequestBody.collect(upTo:)` | An untrusted request; content is read with a limit. `peerAddress` is the address of the connection |
| `Response(title:data:page:)`, `Response(title:at:data:page:)` | A page as HTML, with the data it shows |
| `Response(text:)`, `Response(json:)`, `ResponseBody(_:)`, `ResponseBody(streaming:)` | Complete or streamed content |
| `RequestError(_:_:)` | Stops a request with a status and a message for the client |
| `Headers`, `Status` | Case-insensitive names; values cannot add another header |

`ZindariHummingbird` adds `serve(host:port:)` to `ServerApplication` and `SiteFiles(contentsOf:)`. The API check does not cover adapters.

`ZindariPostgres`:

| API | Behaviour |
|---|---|
| `PostgresDatabase.connect(to:maximumConnections:queryTimeLimit:_:)` | Checks the connection, runs a closure and closes everything afterwards |
| `database.query(_:)`, `database.transaction(_:)` | Values in a query are sent apart from its text. A transaction keeps everything or nothing |
| `database.migrate(_:)`, `Migration(_:_:)` | Makes each change to the structure once, also when servers start together |
| `PostgresSessionStore` | Keeps sessions; needs its `migration` |

The types of PostgresNIO, such as `PostgresQuery`, are visible through it on purpose: hiding them would hide PostgreSQL.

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
