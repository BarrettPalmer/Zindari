import Testing
import ZindariNetworking

private struct Item: ModelObject, Equatable {
    let name: String
    init(name: String) { self.name = name }
    init(from object: JSONObject) throws(JSONError) { name = try object.read("name") }
    func write(to object: inout JSONObject) { object.write(name, as: "name") }
}

private let list = Endpoint(.get, Route("/items"), response: [Item].self)
private let find = Endpoint(.get, Route("/items/{name}", String.self), response: Item.self)
private let create = Endpoint(.post, Route("/items"), request: Item.self, response: Item.self)
private let rename = Endpoint(
    .put, Route("/items/{name}", String.self), request: Item.self, response: Nothing.self)

/// Records requests, and lets a test decide when and how each one ends.
private final class Network {
    private(set) var requests: [OutgoingRequest] = []
    private(set) var cancelled: [Int] = []
    private var deliver: [EndpointClient.Deliver] = []

    var client: EndpointClient {
        EndpointClient { request, deliver in
            let index = self.requests.count
            self.requests.append(request)
            self.deliver.append(deliver)
            return { self.cancelled.append(index) }
        }
    }

    func answer(_ index: Int, status: Int = 200, _ content: String) {
        deliver[index](IncomingResponse(status: status, content: Array(content.utf8)))
    }

    func lose(_ index: Int) { deliver[index](nil) }
}

@Suite struct EndpointRequestTests {
    private let network = Network()
    private let scope = Scope()

    @Test func requestsFollowTheEndpoint() {
        network.client.request(list, in: scope).send()
        network.client.request(find, in: scope).send("a/b")
        network.client.request(create, in: scope).send(Item(name: "é"))
        network.client.request(rename, in: scope).send("old", Item(name: "new"))
        #expect(network.requests.map(\.method) == [.get, .get, .post, .put])
        #expect(network.requests.map(\.path) == ["/items", "/items/a%2Fb", "/items", "/items/old"])
        let contents = network.requests.map { $0.content.map { String(decoding: $0, as: UTF8.self) } }
        #expect(contents == [nil, nil, #"{"name":"é"}"#, #"{"name":"new"}"#])
        scope.dispose()
    }

    @Test func effectsFollowTheState() {
        let request = network.client.request(list, in: scope)
        var seen: [String] = []
        scope.effect {
            seen.append(
                "\(request.state.isLoading) \(request.state.value.map { $0.map(\.name) } ?? ["none"])")
        }
        request.send()
        network.answer(0, #"[{"name":"a"}]"#)
        request.send()
        network.answer(1, "[]")
        #expect(seen == [#"false ["none"]"#, #"true ["none"]"#, #"false ["a"]"#, #"true ["a"]"#, "false []"])
        scope.dispose()
    }

    @Test func everyProblemBecomesAValue() {
        let request = network.client.request(find, in: scope)
        let cases: [(Int, String, RequestFailure)] = [
            (404, "Not here", .refused(status: 404, message: "Not here")),
            (500, "", .refused(status: 500, message: "")),
            (302, "", .refused(status: 302, message: "")),
            (200, "<html>", .unreadable), (200, "", .unreadable), (200, #"{"title":"a"}"#, .unreadable),
        ]
        for (index, (status, content, expected)) in cases.enumerated() {
            request.send("x")
            network.answer(index, status: status, content)
            #expect(request.state.failure == expected)
            #expect(request.state.value == nil && !request.state.isLoading)
        }
        request.send("x")
        network.lose(cases.count)
        #expect(request.state.failure == .unreachable)
        scope.dispose()
    }

    @Test func aNewerReadReplacesTheOlderOne() {
        let request = network.client.request(find, in: scope)
        request.send("old")
        request.send("new")
        #expect(network.cancelled == [0])
        network.answer(1, #"{"name":"new"}"#)
        network.answer(0, #"{"name":"old"}"#)
        #expect(request.state.value == Item(name: "new"))
        scope.dispose()
    }

    @Test func aChangeIsNotSentTwice() {
        let request = network.client.request(create, in: scope)
        request.send(Item(name: "a"))
        request.send(Item(name: "a"))
        #expect(network.requests.count == 1 && network.cancelled.isEmpty)
        network.lose(0)
        request.send(Item(name: "a"))
        #expect(network.requests.count == 2)
        scope.dispose()
    }

    @Test func disposalCancelsAndSilences() {
        let request = network.client.request(list, in: scope)
        request.send()
        scope.dispose()
        network.answer(0, "[]")
        request.send()
        #expect(network.cancelled == [0] && network.requests.count == 1)
        #expect(request.state.isLoading)
    }

    @Test func knownContentIsShownUntilNewContentArrives() {
        let request = network.client.request(find, in: scope, initial: Item(name: "known"))
        #expect(network.requests.isEmpty && !request.state.isLoading)
        request.send("x")
        #expect(request.state.isLoading && request.state.value == Item(name: "known"))
        network.answer(0, #"{"name":"new"}"#)
        #expect(request.state.value == Item(name: "new"))
        scope.dispose()
    }

    @Test func anInactiveClientKeepsLoading() {
        let request = EndpointClient.inactive.request(list, in: scope)
        request.send()
        #expect(request.state.isLoading)
        scope.dispose()
    }

    @Test func aResponseThatArrivesAtOnceIsAccepted() {
        let client = EndpointClient { _, deliver in
            deliver(IncomingResponse(status: 200, content: Array("[]".utf8)))
            return {}
        }
        let request = client.request(list, in: scope)
        request.send()
        request.send()
        #expect(request.state.value == [])
        scope.dispose()
    }
}
