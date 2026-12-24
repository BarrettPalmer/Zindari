import Testing
import ZindariServer

private struct Item: ModelObject {
    let name: String
    let count: Int
    init(from object: JSONObject) throws(JSONError) {
        name = try object.read("name")
        count = try object.read("count")
    }
    func write(to object: inout JSONObject) {
        object.write(name, as: "name")
        object.write(count, as: "count")
    }
}

private let update = Endpoint(
    .put, Route("/items/{id}", Int64.self), request: Item.self, response: [Item].self)
private let remove = Endpoint(.delete, Route("/items/{id}", Int64.self), response: Nothing.self)

private let application = ServerApplication(
    [
        Handler(update, limit: 100) { call in Array(repeating: call.input, count: Int(call.values)) },
        Handler(remove) { call in
            guard call.values == 1 else { throw RequestError(.notFound, "No such item") }
            return Nothing()
        },
    ], files: SiteFiles(["index.html": Array("page".utf8), "app.wasm": [0]]),
    onError: { error, _ in Issue.record(error) })

private func put(_ json: String, type: String? = "application/json") async throws -> (Status, String) {
    var headers = Headers()
    headers["content-type"] = type
    let body = RequestBody(Array(json.utf8))
    let response = await application.respond(to: Request(.put, "/items/2", headers: headers, body: body))
    return (response.status, String(decoding: try await content(of: response), as: UTF8.self))
}

@Suite struct EndpointHandlerTests {
    @Test func modelsArriveAndReturn() async throws {
        let item = #"{"name":"é","count":3}"#
        #expect(try await put(item, type: "Application/JSON; charset=utf-8") == (.ok, "[\(item),\(item)]"))
        let response = await application.respond(to: Request(.delete, "/items/1"))
        #expect(try await content(of: response) == Array("null".utf8))
        #expect(response.headers["content-type"] == "application/json")
        #expect(response.headers["cache-control"] == "no-store")
    }

    @Test(arguments: [
        ("", "The request is not valid JSON"), ("{", "The request is not valid JSON"),
        (#"{"name":"a"}"#, "The field count is missing"), ("[]", "The request has the wrong type"),
        (#"{"name":1,"count":1}"#, "The field name has the wrong type"),
    ])
    func contentThatDoesNotFitIsRefused(json: String, message: String) async throws {
        #expect(try await put(json) == (.badRequest, message))
    }

    @Test func contentThatIsTooLargeIsRefused() async throws {
        #expect(try await put(String(repeating: " ", count: 101)).0 == .contentTooLarge)
    }

    @Test(arguments: [nil, "text/plain", "application/x-www-form-urlencoded", "application/jsonp"])
    func otherTypesAreRefused(type: String?) async throws {
        #expect(try await put(#"{"name":"a","count":1}"#, type: type).0 == .unsupportedMediaType)
    }

    @Test func intendedErrorsKeepTheirMessage() async throws {
        let response = await application.respond(to: Request(.delete, "/items/2"))
        #expect(response.status == .notFound)
        #expect(try await content(of: response) == Array("No such item".utf8))
    }

    @Test func endpointsThatReadCannotHaveContent() async {
        await #expect(processExitsWith: .failure) {
            _ = Endpoint(.get, Route("/items"), request: String.self, response: Nothing.self)
        }
    }
}

@Suite struct SiteFilesTests {
    @Test(arguments: [
        ("/", "text/html; charset=utf-8"), ("/index.html", "text/html; charset=utf-8"),
        ("/app.wasm", "application/wasm"),
    ])
    func filesHaveTheirType(target: String, type: String) async {
        let response = await application.respond(to: Request(.get, target))
        #expect(response.status == .ok)
        #expect(response.headers["content-type"] == type)
        #expect(response.headers["x-content-type-options"] == "nosniff")
    }

    @Test func filesOnlySupportReading() async throws {
        let head = await application.respond(to: Request(.head, "/app.wasm"))
        #expect(head.headers["content-length"] == "1")
        #expect(try await content(of: head).isEmpty)
        #expect(await application.respond(to: Request(.post, "/app.wasm")).headers["allow"] == "GET, HEAD")
        #expect(await application.respond(to: Request(.get, "/none.js")).status == .notFound)
    }
}
