import OrdersShared
import Testing
import ZindariServer

@testable import OrdersServer

/// The login endpoints behind the limits, as `Main` puts them together.
private func application(_ environment: [String: String]) throws -> ServerApplication {
    let codes = LoginCodes(in: MemoryLoginCodeStore(), sender: RecordingEmailSender(), compose: loginEmail)
    return ServerApplication(
        loginHandlers(with: codes),
        middleware: try LoginLimits(environment: environment).middleware
            + [.sessions(in: MemorySessionStore())]
    ) { error, _ in Issue.record(error) }
}

private func status(
    _ application: ServerApplication, _ path: String, _ content: some Model, from peer: String = "192.0.2.1",
    site: String? = nil
) async -> Status {
    var headers = Headers()
    headers["content-type"] = "application/json"
    headers["sec-fetch-site"] = site
    let body = RequestBody(content.json.bytes)
    let request = Request(.post, path, headers: headers, body: body, peerAddress: peer)
    return await application.respond(to: request).status
}

private func codeRequest(_ number: Int) -> CodeRequest {
    CodeRequest(address: "user\(number)@example.com")
}

private var guess: Login { Login(PendingLogin(id: "", address: "ada@example.com"), code: "00000000") }

@Suite struct LoginLimitTests {
    @Test func oneClientCannotHaveCodesSentToManyAddresses() async throws {
        let server = try application([:])
        for number in 1...20 {
            #expect(await status(server, "/api/login-codes", codeRequest(number)) == .ok)
        }
        #expect(await status(server, "/api/login-codes", codeRequest(21)) == .tooManyRequests)
        let other = await status(server, "/api/login-codes", codeRequest(21), from: "192.0.2.2")
        #expect(other == .ok)
        // The other endpoint has a count of its own.
        #expect(await status(server, "/api/session", guess) == .unprocessableContent)
    }

    @Test func oneClientCannotGuessInBulk() async throws {
        let server = try application([:])
        for _ in 1...60 {
            #expect(await status(server, "/api/session", guess) == .unprocessableContent)
        }
        #expect(await status(server, "/api/session", guess) == .tooManyRequests)
    }

    @Test func anotherWebsiteCannotUseUpTheAllowanceOfAVisitor() async throws {
        let server = try application(["LOGIN_CODES_PER_HOUR": "1", "LOGIN_ATTEMPTS_PER_HOUR": "1"])
        for site in ["cross-site", "same-site"] {
            let forged = await status(server, "/api/login-codes", codeRequest(1), site: site)
            #expect(forged == .forbidden)
            #expect(await status(server, "/api/session", guess, site: site) == .forbidden)
        }
        let own = await status(server, "/api/login-codes", codeRequest(1), site: "same-origin")
        #expect(own == .ok)
        #expect(await status(server, "/api/session", guess, site: "none") == .unprocessableContent)
        let second = await status(server, "/api/login-codes", codeRequest(2), site: "same-origin")
        #expect(second == .tooManyRequests)
    }

    @Test func theNumbersAreSettings() async throws {
        let server = try application(["LOGIN_CODES_PER_HOUR": "1", "LOGIN_ATTEMPTS_PER_HOUR": "1"])
        #expect(await status(server, "/api/login-codes", codeRequest(1)) == .ok)
        #expect(await status(server, "/api/login-codes", codeRequest(2)) == .tooManyRequests)
        #expect(await status(server, "/api/session", guess) == .unprocessableContent)
        #expect(await status(server, "/api/session", guess) == .tooManyRequests)
        #expect(try LoginLimits(environment: ["TRUSTED_PROXIES": "2"]).proxies == 2)
    }

    @Test(arguments: [
        ("LOGIN_CODES_PER_HOUR", "0"), ("LOGIN_ATTEMPTS_PER_HOUR", "many"), ("TRUSTED_PROXIES", "-1"),
    ])
    func aWrongNumberStopsTheServer(name: String, value: String) {
        #expect(throws: SettingsError.self) { try LoginLimits(environment: [name: value]) }
    }
}
