import Testing
import ZindariServer

private struct Problem: ModelObject, Error {
    let field: String
    init(field: String) { self.field = field }
    init(from object: JSONObject) throws(JSONError) { field = try object.read("field") }
    func write(to object: inout JSONObject) { object.write(field, as: "field") }
}

private struct Note: ModelObject {
    let text: String
    init(text: String) { self.text = text }
    init(from object: JSONObject) throws(JSONError) { text = try object.read("text") }
    func write(to object: inout JSONObject) { object.write(text, as: "text") }
}

private struct Hidden: Error {}

private let save = Endpoint(.post, Route("/notes"), request: String.self, response: String.self)
    .failing(with: Problem.self)
// A declared type that is not an `Error` can only be thrown inside an `EndpointError`.
private let name = Endpoint(.post, Route("/names"), request: String.self, response: String.self)
    .failing(with: Note.self)
private let plain = Endpoint(.post, Route("/plain"), request: String.self, response: String.self)

private func refuse(_ kind: String) throws -> String {
    switch kind {
    case "value": throw Problem(field: "é")
    case "status": throw EndpointError(Problem(field: "taken"), status: .conflict)
    case "note": throw EndpointError(Note(text: "no"))
    case "request": throw RequestError(.forbidden, "Not yours")
    case "other": throw Hidden()
    default: return kind
    }
}

private func post(_ path: String, _ content: String) async throws -> (Response, String, [String]) {
    let reports = Recorder<String>()
    let application = ServerApplication(
        [
            Handler(save) { call in try refuse(call.input) },
            Handler(name) { call in try refuse(call.input) },
            Handler(plain) { call in try refuse(call.input) },
        ], onError: { failure, _ in reports.add("\(type(of: failure))") })
    var headers = Headers()
    headers["content-type"] = "application/json"
    let body = RequestBody(Array(content.utf8))
    let response = await application.respond(to: Request(.post, path, headers: headers, body: body))
    let text = String(decoding: try await ZindariServerTests.content(of: response), as: UTF8.self)
    return (response, text, await reports.finish())
}

@Suite struct FailableHandlerTests {
    @Test(arguments: [
        ("/notes", "value", Status.unprocessableContent, #"{"field":"é"}"#),
        ("/notes", "status", .conflict, #"{"field":"taken"}"#),
        ("/names", "note", .unprocessableContent, #"{"text":"no"}"#),
    ])
    func declaredErrorsAreSentAsValues(path: String, kind: String, status: Status, json: String) async throws
    {
        let (response, text, errors) = try await post(path, "\"\(kind)\"")
        #expect(response.status == status && text == json && errors.isEmpty)
        #expect(response.headers["content-type"] == "application/vnd.zindari.failure+json")
        #expect(response.headers["cache-control"] == "no-store")
        #expect(response.headers["x-content-type-options"] == "nosniff")
    }

    @Test(arguments: [("/notes", "other"), ("/notes", "note"), ("/names", "value"), ("/plain", "value")])
    func undeclaredErrorsStayHidden(path: String, kind: String) async throws {
        let (response, text, errors) = try await post(path, "\"\(kind)\"")
        #expect(response.status == .internalServerError && errors.count == 1)
        #expect(text == "Something went wrong. Request \(response.headers["x-request-id"] ?? "")")
    }

    @Test func requestErrorsAndSuccessStayAsTheyAre() async throws {
        let (refused, message, _) = try await post("/notes", #""request""#)
        #expect(refused.status == .forbidden && message == "Not yours")
        let (invalid, reason, _) = try await post("/notes", "1")
        #expect(invalid.status == .badRequest && reason == "The request has the wrong type")
        let (saved, text, _) = try await post("/notes", #""fine""#)
        #expect(saved.status == .ok && text == #""fine""#)
        #expect(saved.headers["content-type"] == "application/json")
    }

    @Test func anErrorCannotHaveTheStatusOfSuccess() async {
        await #expect(processExitsWith: .failure) {
            _ = EndpointError("no", status: .ok)
        }
    }
}
