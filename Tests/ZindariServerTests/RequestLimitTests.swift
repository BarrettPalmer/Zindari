import Testing

@testable import ZindariServer

private let start = ContinuousClock.now

private func address(_ number: Int) throws -> IPAddress {
    try #require(IPAddress("10.\(number >> 16 & 255).\(number >> 8 & 255).\(number & 255)"))
}

@Suite struct RequestCountsTests {
    @Test func theLimitEndsAndReturnsExactlyOnTime() async throws {
        let counts = RequestCounts(requests: 3, period: .seconds(30), capacity: 10)
        let client = try address(1)
        let wait = { (after: Duration) in await counts.wait(for: client, at: start + after) }
        for _ in 1...3 { #expect(await wait(.zero) == nil) }
        #expect(await wait(.zero) == .seconds(10))
        #expect(await wait(.seconds(10) - .nanoseconds(1)) == .nanoseconds(1))
        // Refused requests did not count, so one is free now, and only one.
        #expect(await wait(.seconds(10)) == nil)
        #expect(await wait(.seconds(10)) == .seconds(10))
        // A long silence gives back the whole amount, and never more.
        for _ in 1...3 { #expect(await wait(.seconds(1000)) == nil) }
        #expect(await wait(.seconds(1000)) != nil)
    }

    @Test func clientsDoNotShareTheirCounts() async throws {
        let counts = RequestCounts(requests: 1, period: .seconds(60), capacity: 10)
        for client in [try address(1), try address(2), nil] {
            #expect(await counts.wait(for: client, at: start) == nil)
            #expect(await counts.wait(for: client, at: start) != nil)
        }
    }

    @Test func manyClientsUseLimitedMemoryAndRefusedOnesStayRefused() async throws {
        let counts = RequestCounts(requests: 2, period: .seconds(60), capacity: 100)
        let refused = try address(0)
        for _ in 1...2 { #expect(await counts.wait(for: refused, at: start) == nil) }
        for number in 1...5000 {
            #expect(await counts.wait(for: try address(number), at: start) == nil)
            #expect(await counts.clientCount <= 100)
        }
        #expect(await counts.wait(for: refused, at: start) != nil)
    }

    @Test func clientsThatMaySendEverythingAgainAreForgottenFirst() async throws {
        let counts = RequestCounts(requests: 1, period: .seconds(60), capacity: 100)
        for number in 1...100 { _ = await counts.wait(for: try address(number), at: start) }
        _ = await counts.wait(for: try address(101), at: start + .seconds(61))
        #expect(await counts.clientCount == 1)
    }

    @Test func simultaneousRequestsAreCountedExactly() async throws {
        let counts = RequestCounts(requests: 50, period: .seconds(3600), capacity: 10)
        let client = try address(1)
        let allowed = await withTaskGroup(of: Bool.self) { group in
            for _ in 1...500 { group.addTask { await counts.wait(for: client, at: start) == nil } }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(allowed == 50)
    }
}

private func application(_ limit: Middleware) -> ServerApplication {
    ServerApplication(
        [Handler(.get, Route("/")) { _ in Response() }, Handler(.post, Route("/")) { _ in Response() }],
        middleware: [limit]
    ) { error, _ in Issue.record(error) }
}

private func status(
    _ server: ServerApplication, peer: String?, forwarded: [String] = [], method: Method = .get
) async -> Status {
    var headers = Headers()
    for value in forwarded { headers.add(value, for: "X-Forwarded-For") }
    return await server.respond(to: Request(method, "/", headers: headers, peerAddress: peer)).status
}

@Suite struct RequestLimitTests {
    @Test func aRefusalSaysWhenToComeBack() async throws {
        let server = application(.limit(1, per: .seconds(90)))
        #expect(await status(server, peer: "192.0.2.1") == .ok)
        let response = await server.respond(to: Request(.get, "/", peerAddress: "192.0.2.1"))
        #expect(response.status == .tooManyRequests)
        #expect(response.headers["retry-after"] == "90")
        let text = String(decoding: try await content(of: response), as: UTF8.self)
        #expect(text == "Too many requests. Please try again later.")
    }

    @Test func onlyChosenRequestsCount() async {
        let server = application(.limit(1, per: .seconds(60)) { $0.method == .post })
        for _ in 1...3 { #expect(await status(server, peer: "192.0.2.1") == .ok) }
        #expect(await status(server, peer: "192.0.2.1", method: .post) == .ok)
        #expect(await status(server, peer: "192.0.2.1", method: .post) == .tooManyRequests)
        #expect(await status(server, peer: "192.0.2.1") == .ok)
    }

    @Test func requestsWithoutAnAddressShareOneLimit() async {
        let server = application(.limit(1, per: .seconds(60)))
        #expect(await status(server, peer: nil) == .ok)
        #expect(await status(server, peer: "not an address") == .tooManyRequests)
        #expect(await status(server, peer: "192.0.2.1") == .ok)
    }

    @Test func oneIPv6NetworkSharesOneLimit() async {
        let server = application(.limit(1, per: .seconds(60)))
        #expect(await status(server, peer: "2001:db8::1") == .ok)
        #expect(await status(server, peer: "2001:db8::2") == .tooManyRequests)
        #expect(await status(server, peer: "2001:db8:0:1::1") == .ok)
    }

    @Test func withoutAProxyTheHeaderChangesNothing() async {
        let server = application(.limit(1, per: .seconds(60)))
        #expect(await status(server, peer: "192.0.2.1", forwarded: ["198.51.100.1"]) == .ok)
        #expect(await status(server, peer: "192.0.2.1", forwarded: ["198.51.100.2"]) == .tooManyRequests)
    }

    @Test(arguments: [
        (1, ["198.51.100.7"], "198.51.100.7"), (1, ["6.6.6.6, 198.51.100.7"], "198.51.100.7"),
        (1, ["6.6.6.6", "198.51.100.7"], "198.51.100.7"),
        (1, ["6.6.6.6\u{600},198.51.100.7"], "198.51.100.7"),
        (2, ["6.6.6.6, 198.51.100.7 , 10.0.0.2"], "198.51.100.7"),
        (2, ["6.6.6.6,198.51.100.7", "\t10.0.0.2"], "198.51.100.7"),
    ])
    func behindProxiesTheAddressTheFirstOneAddedCounts(proxies: Int, forwarded: [String], client: String) {
        var headers = Headers()
        for value in forwarded { headers.add(value, for: "x-forwarded-for") }
        let request = Request(.get, "/", headers: headers, peerAddress: "10.0.0.1")
        #expect(request.clientAddress(behind: proxies) == IPAddress(client))
    }

    @Test(arguments: [
        (1, []), (1, [""]), (1, ["198.51.100.7, unknown"]), (1, ["198.51.100.7,"]), (2, ["198.51.100.7"]),
    ])
    func aMissingOrBrokenHeaderLeavesTheAddressUnknown(proxies: Int, forwarded: [String]) {
        var headers = Headers()
        for value in forwarded { headers.add(value, for: "x-forwarded-for") }
        let request = Request(.get, "/", headers: headers, peerAddress: "10.0.0.1")
        #expect(request.clientAddress(behind: proxies) == nil)
    }

    @Test func behindAProxyClientsAreCountedSeparately() async {
        let server = application(.limit(1, per: .seconds(60), proxies: 1))
        #expect(await status(server, peer: "10.0.0.1", forwarded: ["198.51.100.1"]) == .ok)
        #expect(await status(server, peer: "10.0.0.1", forwarded: ["198.51.100.2"]) == .ok)
        #expect(
            await status(server, peer: "10.0.0.1", forwarded: ["6.6.6.6, 198.51.100.1"]) == .tooManyRequests)
    }
}
