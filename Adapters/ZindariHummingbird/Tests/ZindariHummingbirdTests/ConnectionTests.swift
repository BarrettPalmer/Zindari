import HTTPTypes
import Hummingbird
import HummingbirdTesting
import NIOCore
import Testing
import ZindariServer

@testable import ZindariHummingbird

private let limited = ServerApplication(
    [Handler(.get, Route("/")) { request in ZindariServer.Response(text: request.peerAddress ?? "nobody") }],
    middleware: [.limit(2, per: .seconds(3600))], onError: { _, _ in })

@Suite struct ConnectionTests {
    @Test func theAddressOfTheConnectionReachesTheApplication() async throws {
        let server = limited.makeHummingbirdApplication(host: "127.0.0.1", port: 0)
        try await server.test(.live) { client in
            let first = try await client.execute(uri: "/", method: .get)
            #expect(String(buffer: first.body) == "127.0.0.1")
            // A header that claims another address changes nothing.
            var headers = HTTPFields()
            headers[try #require(HTTPField.Name("x-forwarded-for"))] = "198.51.100.1"
            let second = try await client.execute(uri: "/", method: .get, headers: headers)
            #expect(second.status == .ok && String(buffer: second.body) == "127.0.0.1")
            let third = try await client.execute(uri: "/", method: .get, headers: headers)
            #expect(third.status == .tooManyRequests)
            #expect(third.headers[try #require(HTTPField.Name("retry-after"))] != nil)
        }
    }
}
