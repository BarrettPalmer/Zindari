import Testing
import ZindariServer

private struct User: Sendable { let name: String }
private struct Failure: Error {}

private func application(
    _ middleware: [Middleware] = [], timeLimit: Duration = .seconds(30), log: Recorder<String> = Recorder(),
    respond: @escaping @Sendable (Request) async throws -> Response
) -> ServerApplication {
    ServerApplication(
        [Handler(.get, Route("/"), respond: respond), Handler(.post, Route("/"), respond: respond)],
        middleware: middleware, trustedOrigins: ["https://admin.example"], timeLimit: timeLimit
    ) { error, _ in log.add("\(error)") }
}

private func text(of response: Response) async throws -> String {
    String(decoding: try await content(of: response), as: UTF8.self)
}

@Suite struct MiddlewareTests {
    @Test func stepsSurroundEachOtherAndTheHandler() async {
        let log = Recorder<String>()
        let step = { (name: String) in
            Middleware { request, next in
                log.add("\(name) in")
                let response = await next(request)
                log.add("\(name) out \(response.status)")
                return response
            }
        }
        let server = application([step("first"), step("second")]) { _ in
            log.add("handler")
            throw RequestError(.conflict, "No")
        }
        #expect(await server.respond(to: Request(.get, "/")).status == .conflict)
        #expect(
            await log.finish() == [
                "first in", "second in", "handler", "second out conflict", "first out conflict",
            ])
    }

    @Test func valuesReachLaterSteps() async throws {
        let step = Middleware { request, next in
            var request = request
            request[User.self] = User(name: "Ada")
            return await next(request)
        }
        let server = application([step]) { Response(text: $0[User.self]?.name ?? "nobody") }
        #expect(try await text(of: await server.respond(to: Request(.get, "/"))) == "Ada")
    }

    @Test func aStepCanStopARequestAndItsErrorsStayHidden() async throws {
        let log = Recorder<String>()
        for (error, status) in [
            (RequestError(.tooManyRequests, "Wait") as any Error, Status.tooManyRequests),
            (Failure(), .internalServerError),
        ] {
            let server = application([Middleware { _, _ in throw error }], log: log) { _ in
                log.add("handler")
                return Response(text: "")
            }
            let response = await server.respond(to: Request(.get, "/"))
            #expect(response.status == status)
            #expect(!(try await text(of: response)).contains("Failure"))
        }
        #expect(await log.finish() == ["Failure()"])
    }

    @Test func everyResponseHasSafeHeadersUnlessAHandlerChoosesOthers() async {
        let server = application { _ in
            var response = Response(text: "")
            response.headers["x-frame-options"] = "SAMEORIGIN"
            return response
        }
        #expect(await server.respond(to: Request(.get, "/")).headers["x-frame-options"] == "SAMEORIGIN")
        let missing = await server.respond(to: Request(.get, "/none"))
        #expect(missing.headers["x-frame-options"] == "DENY")
        #expect(missing.headers["referrer-policy"] == "same-origin")
        #expect(missing.headers["cross-origin-resource-policy"] == "same-origin")
    }
}

@Suite struct TimeLimitTests {
    @Test(.timeLimit(.minutes(1))) func aSlowHandlerIsCancelled() async {
        let log = Recorder<String>()
        let server = application(timeLimit: .milliseconds(30), log: log) { _ in
            try await Task.sleep(for: .seconds(600))
            return Response(text: "late")
        }
        let response = await server.respond(to: Request(.get, "/"))
        #expect(response.status == .serviceUnavailable)
        #expect(response.headers["connection"] == "close")
        #expect(await log.finish() == ["CancellationError()"])
    }

    @Test(.timeLimit(.minutes(1))) func contentThatStopsArrivingIsNeverTakenForComplete() async {
        let log = Recorder<String>()
        let (parts, sender) = AsyncStream<[UInt8]>.makeStream()
        sender.yield(Array("half".utf8))
        let server = application(timeLimit: .milliseconds(30), log: log) { request in
            log.add("read \(try await request.body.collect(upTo: 100).count)")
            return Response(text: "")
        }
        let response = await server.respond(to: Request(.post, "/", body: RequestBody(parts)))
        #expect(response.status == .serviceUnavailable)
        #expect(await log.finish() == ["CancellationError()"])
    }
}

@Suite struct OriginCheckTests {
    private func status(_ method: ZindariServer.Method, _ fields: [String: String]) async -> Status {
        var headers = Headers()
        for (name, value) in fields { headers[name] = value }
        let server = application { _ in Response(text: "done") }
        return await server.respond(to: Request(method, "/", headers: headers)).status
    }

    @Test(arguments: [
        ["sec-fetch-site": "same-origin"], ["sec-fetch-site": "none", "cookie": "a=1"], [:],
        ["origin": "https://shop.example", "host": "shop.example", "cookie": "a=1"],
        ["origin": "http://127.0.0.1:80", "host": "127.0.0.1:80"],
        ["origin": "https://admin.example", "sec-fetch-site": "cross-site", "host": "shop.example"],
    ])
    func acceptsTheOwnWebsiteAndPrograms(fields: [String: String]) async {
        #expect(await status(.post, fields) == .ok)
    }

    @Test(arguments: [
        ["sec-fetch-site": "cross-site"], ["sec-fetch-site": "same-site"],
        ["sec-fetch-site": "cross-site", "origin": "https://shop.example", "host": "shop.example"],
        ["origin": "https://evil.example", "host": "shop.example"],
        ["origin": "null", "host": "shop.example"],
        ["origin": "https://shop.example.evil.example", "host": "shop.example"],
        ["origin": "https://shop.example:8443", "host": "shop.example"],
        ["origin": "https://shop.example"], ["cookie": "a=1"],
    ])
    func refusesOthersAndUnclearSenders(fields: [String: String]) async {
        #expect(await status(.post, fields) == .forbidden)
        #expect(await status(.get, fields) == .ok)
    }
}
