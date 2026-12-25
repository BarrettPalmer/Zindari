import HTTPTypes
import Hummingbird
import HummingbirdTesting
import NIOCore
import NIOPosix
import Testing
import ZindariServer

@testable import ZindariHummingbird

/// Sends text to a real server and returns everything it answers until it closes the connection.
///
/// `drip` is sent again and again, as a client does that wants to keep a connection forever.
private func exchange(
    _ text: String, idleTimeout: TimeAmount = .seconds(60), drip: String? = nil
) async throws -> String {
    let server = application.makeHummingbirdApplication(host: "127.0.0.1", port: 0, idleTimeout: idleTimeout)
    return try await server.test(.live) { client in
        let port = try #require(client.port)
        let channel = try await ClientBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .connect(host: "localhost", port: port) { channel in
                channel.eventLoop.makeCompletedFuture {
                    try NIOAsyncChannel<ByteBuffer, ByteBuffer>(wrappingChannelSynchronously: channel)
                }
            }
        return try await channel.executeThenClose { inbound, outbound in
            try await outbound.write(ByteBuffer(string: text))
            return try await readAnswer(from: inbound, sending: drip, to: outbound)
        }
    }
}

private func readAnswer(
    from inbound: NIOAsyncChannelInboundStream<ByteBuffer>, sending drip: String?,
    to outbound: NIOAsyncChannelOutboundWriter<ByteBuffer>
) async throws -> String {
    try await withThrowingTaskGroup(of: Void.self) { group in
        group.addTask {
            while let drip {
                try await Task.sleep(for: .milliseconds(50))
                try await outbound.write(ByteBuffer(string: drip))
            }
        }
        defer { group.cancelAll() }
        var answer = ""
        for try await part in inbound { answer += String(buffer: part) }
        return answer
    }
}

@Suite struct HummingbirdServerTests {
    @Test(arguments: [
        (ZindariServer.Method.get, "/", ""), (.get, "/orders/a%2Fb?x=1", ""),
        (.get, "/orders/../orders/1", ""),
        (.get, "/orders/%2e%2e", ""), (.head, "/", ""), (.delete, "/orders/1", ""), (.put, "/orders/1", "x"),
        (.post, "/echo", "text é"), (.post, "/echo", String(repeating: "x", count: 100_000)),
        (.post, "/echo", String(repeating: "x", count: 100_001)), (.get, "/stream", ""),
        (.get, "/broken", ""),
        (.get, "/none", ""),
    ])
    func theNetworkChangesNothing(method: ZindariServer.Method, target: String, content: String) async throws
    {
        let direct = await application.respond(
            to: ZindariServer.Request(method, target, body: ZindariServer.RequestBody(Array(content.utf8))))
        let directBytes = try await bytes(of: direct)
        let server = application.makeHummingbirdApplication(host: "127.0.0.1", port: 0)
        let networkMethod = try #require(HTTPRequest.Method(method.rawValue))
        let answer = try await server.test(.live) { client in
            try await client.execute(uri: target, method: networkMethod, body: ByteBuffer(string: content))
        }
        #expect(answer.status.code == direct.status.rawValue)
        // The text of an unexpected error contains the request's own identifier.
        if direct.status != .internalServerError { #expect(Array(buffer: answer.body) == directBytes) }
        for field in direct.headers.fields where field.name != "x-request-id" {
            let name = try #require(HTTPField.Name(field.name))
            #expect(answer.headers[values: name].contains(field.value), "\(field.name)")
        }
        #expect(answer.headers[try #require(HTTPField.Name("x-request-id"))]?.isEmpty == false)
    }

    @Test func headersArriveCompletelyAndCannotBeInjected() async throws {
        let answer = try await exchange(
            "GET /headers HTTP/1.1\r\nHost: shop.example\r\nX-Twice: 1\r\nX-Twice: 2\r\nConnection: close\r\n\r\n"
        )
        for line in ["host=shop.example", "x-twice=1", "x-twice=2"] { #expect(answer.contains(line)) }
        let head = answer.lowercased().split(separator: "\r\n").map(String.init)
        #expect(head.contains("set-cookie: a=1") && head.contains("set-cookie: b=2"))
        #expect(!head.contains { $0.hasPrefix("x-injected") })
    }

    @Test func answersWithoutContentKeepTheConnectionInStep() async throws {
        let answer = try await exchange(
            "HEAD / HTTP/1.1\r\nHost: a\r\n\r\nDELETE /orders/1 HTTP/1.1\r\nHost: a\r\n\r\n"
                + "GET /orders/last HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n")
        #expect(answer.components(separatedBy: "HTTP/1.1 ").count == 4)
        #expect(!answer.contains("home"))
        #expect(answer.hasSuffix("\r\n\r\norder last"))
    }

    @Test func anInterruptedStreamIsNotShownAsComplete() async throws {
        let answer = try await exchange("GET /interrupted HTTP/1.1\r\nHost: a\r\n\r\n")
        #expect(answer.contains("begin"))
        #expect(!answer.contains("\r\n0\r\n"))
    }

    @Test(arguments: [
        "BREW /orders/1 HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n",
        "GET / HTTP/1.1\r\nHost: a\r\nContent-Length: 5\r\nTransfer-Encoding: chunked\r\n\r\n0\r\n\r\n",
        "GET / HTTP/1.1\r\nHost: a\r\nContent-Length: 1\r\nContent-Length: 2\r\n\r\nab",
        "nonsense\r\n\r\n",
    ])
    func malformedAndUnknownRequestsNeverSucceed(text: String) async throws {
        #expect(!(try await exchange(text)).contains(" 200 "))
    }

    @Test(arguments: [
        "", "GET / HTTP/1.1\r\nHost: a\r\n", "POST /echo HTTP/1.1\r\nHost: a\r\nContent-Length: 9\r\n\r\nab",
    ])
    func silentConnectionsAreClosed(start: String) async throws {
        let clock = ContinuousClock()
        let begin = clock.now
        let answer = try await exchange(start, idleTimeout: .milliseconds(300))
        #expect(!answer.contains(" 201 "))
        #expect(clock.now - begin < .seconds(10))
    }

    /// `/echo` reads the content, `/stuck` does not.
    @Test(.timeLimit(.minutes(1)), arguments: ["/echo", "/stuck"])
    func aClientThatSendsVerySlowlyIsStopped(target: String) async throws {
        let clock = ContinuousClock()
        let begin = clock.now
        do {
            let answer = try await exchange(
                "POST \(target) HTTP/1.1\r\nHost: a\r\nContent-Length: 90000\r\n\r\n",
                idleTimeout: .seconds(20), drip: "x")
            #expect(answer.contains(" 503 "))
        } catch is IOError {
            // The client was still sending when the server closed, so the system may drop the answer.
        }
        #expect(clock.now - begin < .seconds(10))
    }

    @Test func aSlowHandlerIsNotASilentConnection() async throws {
        let answer = try await exchange(
            "GET /slow HTTP/1.1\r\nHost: a\r\nConnection: close\r\n\r\n", idleTimeout: .milliseconds(300))
        #expect(answer.hasSuffix("finished"))
    }
}
