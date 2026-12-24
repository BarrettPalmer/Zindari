import Testing
import ZindariRouter
import ZindariServer

private struct Secret: Error {
    let password = "hunter2"
}

/// Collects what an adapter would send.
func content(of response: Response) async throws -> [UInt8] {
    let sent = Recorder<[UInt8]>()
    try await response.body.write { sent.add($0) }
    return await sent.finish().flatMap { $0 }
}

private func text(of response: Response) async throws -> String {
    String(decoding: try await content(of: response), as: UTF8.self)
}

private func makeApplication(log: Recorder<String> = Recorder()) -> ServerApplication {
    ServerApplication(
        [
            Handler(.get, Route("/")) { _ in Response(text: "home") },
            Handler(.get, Route("/orders/new")) { _ in Response(text: "new") },
            Handler(.get, Route("/orders/{id}", Int64.self)) { _, id in Response(text: "order \(id)") },
            Handler(.delete, Route("/orders/{id}", Int64.self)) { _, _ in
                Response(status: .noContent, text: "ignored")
            },
            Handler(.get, Route("/{a}/{b}/{c}", String.self, Int.self, String.self)) { _, values in
                Response(text: "\(values.0)|\(values.1)|\(values.2)")
            },
            Handler(.post, Route("/orders")) { request in
                Response(status: .created, body: ResponseBody(try await request.body.collect(upTo: 8)))
            },
            Handler(.get, Route("/broken")) { _ in throw Secret() },
            Handler(.get, Route("/forbidden")) { _ in throw RequestError(.forbidden, "Not yours") },
            Handler(.get, Route("/stream")) { _ in
                Response(
                    body: ResponseBody { send in
                        try await send([1, 2])
                        try await send([3])
                        throw Secret()
                    })
            },
            Handler(.get, Route("/framing")) { _ in
                var response = Response(text: "four")
                response.headers["Content-Length"] = "2"
                response.headers["Transfer-Encoding"] = "chunked"
                return response
            },
        ],
        onError: { error, request in log.add("\(request.id) \(error)") })
}

@Suite struct ServerApplicationTests {
    @Test(arguments: [
        ("/", "home"), ("/?a=/orders", "home"), ("/orders/new", "new"), ("/orders/42", "order 42"),
        ("/a%2Fb/7/%C3%A9", "a/b|7|é"),
    ])
    func findsTheHandlerWithTypedValues(target: String, expected: String) async throws {
        let response = await makeApplication().respond(to: Request(.get, target))
        #expect(response.status == .ok)
        #expect(try await text(of: response) == expected)
    }

    @Test(arguments: [
        "/none", "/orders/x", "/orders/../orders/1", "/orders/1/", "*", "", "http://other.example/",
    ])
    func unknownAndUnclearAddressesAreNotFound(target: String) async {
        #expect(await makeApplication().respond(to: Request(.get, target)).status == .notFound)
    }

    @Test func otherMethodsAreRefusedWithTheAllowedOnes() async {
        let response = await makeApplication().respond(to: Request(.put, "/orders/1"))
        #expect(response.status == .methodNotAllowed)
        #expect(response.headers["Allow"] == "GET, HEAD, DELETE")
    }

    @Test func headDescribesTheContentWithoutSendingIt() async throws {
        let response = await makeApplication().respond(to: Request(.head, "/orders/42"))
        #expect(response.status == .ok)
        #expect(response.headers["content-length"] == "8")
        #expect(try await content(of: response).isEmpty)
    }

    @Test func aStatusWithoutContentSendsNone() async throws {
        let response = await makeApplication().respond(to: Request(.delete, "/orders/42"))
        #expect(response.headers["content-length"] == nil)
        #expect(try await content(of: response).isEmpty)
    }

    @Test func onlyTheContentDecidesAboutItsLength() async {
        let response = await makeApplication().respond(to: Request(.get, "/framing"))
        #expect(response.headers["content-length"] == "4")
        #expect(response.headers["transfer-encoding"] == nil)
    }

    @Test func unexpectedErrorsAreLoggedAndNeverShown() async throws {
        let log = Recorder<String>()
        let request = Request(.get, "/broken")
        let response = await makeApplication(log: log).respond(to: request)
        let shown = try await text(of: response)
        #expect(response.status == .internalServerError)
        #expect(shown.contains(request.id) && !shown.contains("hunter2") && !shown.contains("Secret"))
        #expect(response.headers["x-request-id"] == request.id)
        #expect((0..<100).allSatisfy { _ in Request(.get, "/").id.count == 16 })
        #expect(await log.finish().first?.hasPrefix(request.id) == true)
    }

    @Test func intendedErrorsReachTheClientAndNotTheLog() async throws {
        let log = Recorder<String>()
        let response = await makeApplication(log: log).respond(to: Request(.get, "/forbidden"))
        #expect(response.status == .forbidden)
        #expect(try await text(of: response) == "Not yours")
        #expect(await log.finish().isEmpty)
    }

    @Test func aFailureWhileStreamingIsLogged() async {
        let log = Recorder<String>()
        let response = await makeApplication(log: log).respond(to: Request(.get, "/stream"))
        #expect(response.headers["content-length"] == nil)
        let sent = Recorder<[UInt8]>()
        await #expect(throws: Secret.self) {
            try await response.body.write { sent.add($0) }
        }
        #expect(await sent.finish() == [[1, 2], [3]])
        #expect(await log.finish().count == 1)
    }

    @Test func contentIsLimitedWhileItArrives() async throws {
        let taken = Recorder<Void>()
        let endless = AsyncStream<[UInt8]> {
            taken.add(())
            return [0, 0, 0]
        }
        let application = makeApplication()
        let refused = await application.respond(to: Request(.post, "/orders", body: RequestBody(endless)))
        #expect(refused.status == .contentTooLarge)
        #expect(await taken.finish().count == 3)

        let accepted = await application.respond(
            to: Request(.post, "/orders", body: RequestBody(Array(1...8))))
        #expect(accepted.status == .created)
        #expect(try await content(of: accepted) == Array(1...8))
    }
}

@Suite struct HeadersTests {
    @Test func namesIgnoreCaseAndValuesKeepTheirOrder() {
        var headers = Headers()
        headers.add("a=1", for: "Set-Cookie")
        headers.add("b=2", for: "set-cookie")
        #expect(headers["SET-COOKIE"] == "a=1")
        #expect(headers.fields.map(\.value) == ["a=1", "b=2"])
        headers["Set-Cookie"] = "c=3"
        #expect(headers.fields.map(\.value) == ["c=3"])
        headers["set-cookie"] = nil
        #expect(headers.fields.isEmpty)
    }

    @Test func untrustedValuesCannotAddAHeader() {
        var headers = Headers()
        headers["location"] = "/a\r\nset-cookie: admin=1\0\u{7F}é\tb"
        #expect(headers["location"] == "/a  set-cookie: admin=1  é\tb")
    }

    @Test func invalidNamesStop() async {
        await #expect(processExitsWith: .failure) {
            var headers = Headers()
            headers["a: b\r\nc"] = "d"
        }
    }
}
