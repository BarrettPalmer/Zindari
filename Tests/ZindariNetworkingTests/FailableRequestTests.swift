import Testing
import ZindariNetworking

private struct Problem: ModelObject, Equatable {
    let field: String
    init(field: String) { self.field = field }
    init(from object: JSONObject) throws(JSONError) { field = try object.read("field") }
    func write(to object: inout JSONObject) { object.write(field, as: "field") }
}

private let save = Endpoint(.post, Route("/items"), request: String.self, response: String.self)
    .failing(with: Problem.self)
private let find = Endpoint(.get, Route("/items/{name}", String.self), response: String.self)
    .failing(with: Problem.self)
private let plain = Endpoint(.get, Route("/items"), response: String.self)

/// Records requests, and lets a test decide when and how each one ends.
private final class Network {
    private var deliver: [EndpointClient.Deliver] = []
    var count: Int { deliver.count }

    var client: EndpointClient {
        EndpointClient { _, deliver in
            self.deliver.append(deliver)
            return {}
        }
    }

    func answer(_ index: Int, status: Int = 422, declared: Bool = true, _ content: String) {
        let response = IncomingResponse(
            status: status, content: Array(content.utf8), isDeclaredFailure: declared)
        deliver[index](response)
    }
}

@Suite struct FailableRequestTests {
    private let network = Network()
    private let scope = Scope()

    @Test func aDeclaredErrorArrivesAsAValue() {
        let request = network.client.request(save, in: scope)
        var seen: [String] = []
        scope.effect { seen.append(request.declaredFailure?.field ?? "none") }
        request.send("a")
        network.answer(0, status: 409, #"{"field":"name"}"#)
        #expect(request.declaredFailure == Problem(field: "name"))
        #expect(request.state.failure == .refused(status: 409, message: ""))
        request.send("a")
        #expect(request.declaredFailure == nil)
        network.answer(1, status: 200, declared: false, #""saved""#)
        #expect(request.declaredFailure == nil && request.state.value == "saved")
        #expect(seen == ["none", "none", "name", "none", "none"])
        scope.dispose()
    }

    @Test(arguments: ["", "<html>", "{", "null", #"{"field":1}"#])
    func aDeclaredErrorThatDoesNotFitIsUnreadable(content: String) {
        let request = network.client.request(save, in: scope)
        request.send("a")
        network.answer(0, content)
        #expect(request.declaredFailure == nil && request.state.failure == .unreadable)
        scope.dispose()
    }

    @Test func unmarkedContentIsNeverReadAsADeclaredError() {
        let request = network.client.request(save, in: scope)
        request.send("a")
        network.answer(0, status: 502, declared: false, #"{"field":"proxy"}"#)
        #expect(request.declaredFailure == nil)
        #expect(request.state.failure == .refused(status: 502, message: #"{"field":"proxy"}"#))
        scope.dispose()
    }

    @Test func anEndpointWithoutErrorsShowsNoDeclaredContent() {
        let request = network.client.request(plain, in: scope)
        request.send()
        network.answer(0, #"{"field":"name"}"#)
        #expect(request.state.failure == .refused(status: 422, message: ""))
        scope.dispose()
    }

    @Test func anOldErrorDoesNotReplaceANewerAnswer() {
        let request = network.client.request(find, in: scope)
        request.send("old")
        request.send("new")
        network.answer(1, #"{"field":"new"}"#)
        network.answer(0, #"{"field":"old"}"#)
        #expect(request.declaredFailure == Problem(field: "new"))
        scope.dispose()
    }

    @Test func aChangeIsNotSentTwice() {
        let request = network.client.request(save, in: scope)
        request.send("a")
        request.send("a")
        #expect(network.count == 1)
        scope.dispose()
    }
}
