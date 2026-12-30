import OrdersShared
import Testing
import ZindariServer

@testable import OrdersServer

/// The endpoints for logging in, with the mailboxes that they reach.
private struct Site {
    let sender = RecordingEmailSender()
    let application: ServerApplication

    init() {
        let codes = LoginCodes(in: MemoryLoginCodeStore(), sender: sender, compose: loginEmail)
        application = ServerApplication(
            loginHandlers(with: codes) + endpointHandlers(for: MemoryOrderStore()),
            middleware: [.sessions(in: MemorySessionStore())]
        ) { error, _ in Issue.record(error) }
    }

    func post(_ path: String, _ content: some Model) async throws -> (response: Response, content: [UInt8]) {
        var headers = Headers()
        headers["content-type"] = "application/json"
        let body = RequestBody(content.json.bytes)
        let response = await application.respond(to: Request(.post, path, headers: headers, body: body))
        let recorder = RecordingContent()
        try await response.body.write { await recorder.add($0) }
        return (response, await recorder.bytes)
    }

    func requestCode(for address: String) async throws -> PendingLogin {
        let answer = try await post("/api/login-codes", CodeRequest(address: address))
        #expect(answer.response.status == .ok)
        return try PendingLogin(json: JSONValue(parsing: answer.content))
    }

    func lastCode() async throws -> String {
        let text = try #require(await sender.messages.last?.text)
        return String(try #require(text.firstMatch(of: /Your code is ([0-9]{8})\./)).1)
    }
}

private actor RecordingContent {
    private(set) var bytes: [UInt8] = []
    func add(_ part: [UInt8]) { bytes += part }
}

@Suite struct LoginTests {
    @Test func aCodeFromTheMessageLogsIn() async throws {
        let site = Site()
        let pending = try await site.requestCode(for: " Ada@Example.com ")
        #expect(pending.address == "ada@example.com")
        let message = try #require(await site.sender.messages.first)
        let code = try await site.lastCode()
        #expect(message.recipient.text == "ada@example.com")
        #expect(message.html.contains(code) && !message.subject.contains(code))
        let answer = try await site.post("/api/session", Login(pending, code: code))
        #expect(answer.response.status == .ok)
        #expect(answer.response.headers["set-cookie"]?.hasPrefix("__Host-session=") == true)
    }

    @Test func theAnswerDoesNotTellWhetherAnAddressIsKnown() async throws {
        let site = Site()
        let ada = try await site.requestCode(for: "ada@example.com")
        let login = try await site.post("/api/session", Login(ada, code: site.lastCode()))
        #expect(login.response.status == .ok)
        // Ada has an account now, and Eve does not.
        for address in ["ada@example.com", "eve@example.com"] {
            let answer = try await site.post("/api/login-codes", CodeRequest(address: address))
            let pending = try PendingLogin(json: JSONValue(parsing: answer.content))
            #expect(pending.id.count == 64 && pending.address == address)
            #expect(answer.response.status == .ok && answer.content.count == ada.json.bytes.count)
            #expect(answer.response.headers["set-cookie"] == nil)
            let guess = try await site.post(
                "/api/session", Login(PendingLogin(id: ada.id, address: address), code: "00000000"))
            #expect(guess.response.status == .unprocessableContent)
            #expect(String(decoding: guess.content, as: UTF8.self).hasPrefix("This code is wrong"))
        }
        #expect(await site.sender.messages.count == 3)
    }

    @Test func anAnswerNeverContainsTheCode() async throws {
        let site = Site()
        let answer = try await site.post("/api/login-codes", CodeRequest(address: "ada@example.com"))
        #expect(try await !String(decoding: answer.content, as: UTF8.self).contains(site.lastCode()))
    }

    @Test func nobodyLogsInWithoutTheRightValues() async throws {
        let site = Site()
        let pending = try await site.requestCode(for: "ada@example.com")
        let code = try await site.lastCode()
        let logins = [
            Login(PendingLogin(id: pending.id, address: "eve@example.com"), code: code),
            Login(PendingLogin(id: "", address: pending.address), code: code),
            Login(
                PendingLogin(id: pending.id, address: "ada@example.com\r\nBcc: eve@example.com"), code: code),
            Login(pending, code: ""),
        ]
        for login in logins {
            let answer = try await site.post("/api/session", login)
            #expect(answer.response.status == .unprocessableContent)
            #expect(answer.response.headers["set-cookie"] == nil)
        }
    }

    @Test(arguments: ["", "Ada", "ada@example.com\nBcc: eve@example.com"])
    func aWrongAddressGetsNoMessage(address: String) async throws {
        let site = Site()
        let answer = try await site.post("/api/login-codes", CodeRequest(address: address))
        #expect(answer.response.status == .unprocessableContent)
        #expect(await site.sender.messages.isEmpty)
    }
}
