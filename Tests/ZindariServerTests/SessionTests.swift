import Testing
import ZindariServer

private func makeApplication(
    _ store: any SessionStore, lifetime: Duration = .seconds(60), isSecure: Bool = true
) -> ServerApplication {
    ServerApplication(
        [
            Handler(.get, Route("/me")) { Response(text: try await $0.session.requireUser()) },
            Handler(.get, Route("/public")) { _ in Response(text: "public") },
            Handler(.post, Route("/login/{name}", String.self)) { request, name in
                try await request.session.logIn(as: name)
                return Response(text: try await request.session.user() ?? "nobody")
            },
            Handler(.post, Route("/logout")) { request in
                try await request.session.logOut()
                return Response(text: try await request.session.user() ?? "nobody")
            },
        ],
        middleware: [.sessions(in: store, lifetime: lifetime, isSecure: isSecure)], onError: { _, _ in })
}

/// Sends a request as a browser with this cookie does.
private func send(
    _ method: ZindariServer.Method, _ target: String, cookie: String? = nil, to server: ServerApplication
) async -> Response {
    var headers = Headers()
    headers["cookie"] = cookie
    headers["sec-fetch-site"] = "same-origin"
    return await server.respond(to: Request(method, target, headers: headers))
}

private func cookie(from response: Response) throws -> String {
    let field = try #require(response.headers["set-cookie"])
    return String(try #require(field.split(separator: ";").first))
}

private func text(of response: Response) async throws -> String {
    String(decoding: try await content(of: response), as: UTF8.self)
}

private struct Unreachable: Error {}

/// A store that must not be asked.
private struct BrokenStore: SessionStore {
    func user(ofSession id: String) async throws -> String? { throw Unreachable() }
    func save(session id: String, user: String, lifetime: Duration) async throws { throw Unreachable() }
    func remove(session id: String) async throws { throw Unreachable() }
}

@Suite struct SessionTests {
    @Test func loggingInAndOut() async throws {
        let server = makeApplication(MemorySessionStore())
        #expect(await send(.get, "/me", to: server).status == .unauthorized)
        let login = await send(.post, "/login/Ada", to: server)
        #expect(try await text(of: login) == "Ada")
        let session = try cookie(from: login)
        let me = await send(.get, "/me", cookie: "a=b; \(session); c", to: server)
        #expect(try await text(of: me) == "Ada")
        #expect(me.headers["set-cookie"] == nil)

        let logout = await send(.post, "/logout", cookie: session, to: server)
        #expect(try await text(of: logout) == "nobody")
        #expect(logout.headers["set-cookie"]?.hasPrefix("__Host-session=; Max-Age=0; Path=/;") == true)
        #expect(await send(.get, "/me", cookie: session, to: server).status == .unauthorized)
    }

    @Test func theCookieIsProtected() async throws {
        let login = await send(.post, "/login/Ada", to: makeApplication(MemorySessionStore()))
        let field = try #require(login.headers["set-cookie"])
        let parts = field.split(separator: "; ")
        #expect(parts.dropFirst() == ["Max-Age=60", "Path=/", "HttpOnly", "SameSite=Lax", "Secure"])
        #expect(try #require(parts.first).wholeMatch(of: /__Host-session=[0-9a-f]{64}/) != nil)
        #expect(login.headers["cache-control"] == "no-store")

        let plain = await send(
            .post, "/login/Ada", to: makeApplication(MemorySessionStore(), isSecure: false))
        #expect(plain.headers["set-cookie"]?.hasPrefix("session=") == true)
        #expect(plain.headers["set-cookie"]?.contains("Secure") == false)
    }

    @Test func everyLoginGetsANewIdentifierAndEndsTheOldSession() async throws {
        let server = makeApplication(MemorySessionStore())
        let first = try cookie(from: await send(.post, "/login/Ada", to: server))
        let second = try cookie(from: await send(.post, "/login/Grace", cookie: first, to: server))
        #expect(first != second)
        #expect(await send(.get, "/me", cookie: first, to: server).status == .unauthorized)
        #expect(try await text(of: await send(.get, "/me", cookie: second, to: server)) == "Grace")
    }

    @Test func anIdentifierFromOutsideIsNeverUsed() async throws {
        let server = makeApplication(MemorySessionStore())
        let planted = "__Host-session=" + String(repeating: "a", count: 64)
        let login = await send(.post, "/login/Ada", cookie: planted, to: server)
        #expect(try cookie(from: login) != planted)
        #expect(await send(.get, "/me", cookie: planted, to: server).status == .unauthorized)
    }

    @Test func sessionsEnd() async throws {
        let server = makeApplication(MemorySessionStore(), lifetime: .milliseconds(1))
        let session = try cookie(from: await send(.post, "/login/Ada", to: server))
        try await Task.sleep(for: .milliseconds(5))
        #expect(await send(.get, "/me", cookie: session, to: server).status == .unauthorized)
    }

    @Test func theStoreIsAskedOnlyWhenNeeded() async {
        let server = makeApplication(BrokenStore())
        let valid = "__Host-session=" + String(repeating: "a", count: 64)
        #expect(await send(.get, "/public", cookie: valid, to: server).status == .ok)
        #expect(await send(.get, "/me", cookie: valid, to: server).status == .internalServerError)
        for wrong in ["__Host-session=", "__Host-session=' OR 1", "__Host-sessio=a", ""] {
            #expect(await send(.get, "/me", cookie: wrong, to: server).status == .unauthorized)
        }
        let failed = await send(.post, "/login/Ada", to: server)
        #expect(failed.status == .internalServerError)
        #expect(failed.headers["set-cookie"]?.contains("Max-Age=0") == true)
    }

    @Test func withoutTheMiddlewareARequestFailsInsteadOfLookingLoggedOut() async {
        let server = ServerApplication(
            [Handler(.get, Route("/")) { Response(text: try await $0.session.user() ?? "nobody") }],
            onError: { _, _ in })
        #expect(await server.respond(to: Request(.get, "/")).status == .internalServerError)
    }
}
