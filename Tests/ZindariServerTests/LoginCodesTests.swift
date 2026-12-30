import Testing
import ZindariServer

private struct Failure: Error {}

private struct BrokenSender: EmailSender {
    func send(_ message: EmailMessage) async throws { throw Failure() }
}

/// A store that must not be asked.
private struct UnreachableStore: LoginCodeStore {
    func save(_ login: LoginCode, limit: Int, period: Duration) async throws -> Bool { throw Failure() }
    func redeem(_ code: String, id: String, address: EmailAddress) async throws -> Bool { throw Failure() }
}

/// Login codes, and the mailboxes that they reach.
private struct Setup {
    let codes: LoginCodes
    let sender = RecordingEmailSender()
    let ada: EmailAddress
    let eve: EmailAddress

    init(store: any LoginCodeStore = MemoryLoginCodeStore(), lifetime: Duration = .seconds(600)) throws {
        codes = LoginCodes(in: store, sender: sender, lifetime: lifetime) { address, code in
            EmailMessage(to: address, subject: "", text: code, html: "")
        }
        ada = try #require(EmailAddress("ada@example.com"))
        eve = try #require(EmailAddress("eve@example.com"))
    }

    func send(to address: EmailAddress) async throws -> (id: String, code: String) {
        let id = try await codes.send(to: address)
        let message = try #require(await sender.messages.last)
        #expect(message.recipient == address)
        return (id, message.text)
    }

    func isRefused(_ code: String, id: String, address: EmailAddress) async -> Bool {
        do {
            try await codes.confirm(code, id: id, address: address)
            return false
        } catch {
            // The same answer for every reason.
            let answer = RequestError(
                .unprocessableContent, "This code is wrong or no longer valid. You can request a new one.")
            #expect(error as? RequestError == answer)
            return true
        }
    }
}

/// Another code of the same form.
private func wrong(_ code: String) -> String {
    (code.first == "0" ? "1" : "0") + code.dropFirst()
}

@Suite struct LoginCodesTests {
    @Test func aCodeWorksOnce() async throws {
        let setup = try Setup()
        let (id, code) = try await setup.send(to: setup.ada)
        #expect(code.wholeMatch(of: /[0-9]{8}/) != nil && id.wholeMatch(of: /[0-9a-f]{64}/) != nil)
        try await setup.codes.confirm(" \(code.prefix(4)) \(code.suffix(4))\n", id: id, address: setup.ada)
        #expect(await setup.isRefused(code, id: id, address: setup.ada))
    }

    @Test func aCodeEnds() async throws {
        let setup = try Setup(lifetime: .milliseconds(1))
        let (id, code) = try await setup.send(to: setup.ada)
        try await Task.sleep(for: .milliseconds(5))
        #expect(await setup.isRefused(code, id: id, address: setup.ada))
    }

    @Test func aCodeBelongsToOneAddressAndOneBrowser() async throws {
        let setup = try Setup()
        let (id, code) = try await setup.send(to: setup.ada)
        let (otherID, otherCode) = try await setup.send(to: setup.eve)
        #expect(await setup.isRefused(code, id: id, address: setup.eve))
        #expect(await setup.isRefused(code, id: otherID, address: setup.ada))
        #expect(await setup.isRefused(code, id: String(repeating: "0", count: 64), address: setup.ada))
        // Neither wrong guesses nor newer codes take a code away from its owner.
        try await setup.codes.confirm(code, id: id, address: setup.ada)
        try await setup.codes.confirm(otherCode, id: otherID, address: setup.eve)
    }

    @Test func fourMistakesAreAllowedAndTheFifthEndsTheCode() async throws {
        let setup = try Setup()
        for (mistakes, isRefused) in [(4, false), (5, true)] {
            let (id, code) = try await setup.send(to: setup.ada)
            for _ in 0..<mistakes {
                #expect(await setup.isRefused(wrong(code), id: id, address: setup.ada))
            }
            #expect(await setup.isRefused(code, id: id, address: setup.ada) == isRefused)
        }
    }

    @Test func parallelGuessesDoNotGetMoreAttempts() async throws {
        let setup = try Setup()
        let (id, code) = try await setup.send(to: setup.ada)
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<5 {
                group.addTask { #expect(await setup.isRefused(wrong(code), id: id, address: setup.ada)) }
            }
        }
        #expect(await setup.isRefused(code, id: id, address: setup.ada))
    }

    @Test func aCodeWorksOnceEvenInParallel() async throws {
        let setup = try Setup()
        let (id, code) = try await setup.send(to: setup.ada)
        let successes = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<50 {
                group.addTask { await !setup.isRefused(code, id: id, address: setup.ada) }
            }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        #expect(successes == 1)
    }

    @Test func anAddressGetsFiveCodesInAnHour() async throws {
        let setup = try Setup()
        let sent = await withTaskGroup(of: Bool.self) { group in
            for _ in 0..<50 {
                group.addTask {
                    do {
                        _ = try await setup.codes.send(to: setup.ada)
                        return true
                    } catch {
                        #expect((error as? RequestError)?.status == .tooManyRequests)
                        return false
                    }
                }
            }
            return await group.reduce(0) { $0 + ($1 ? 1 : 0) }
        }
        let messages = await setup.sender.messages
        #expect(sent == 5 && messages.count == 5)
        #expect(Set(messages.map(\.text)).count == 5)
        _ = try await setup.send(to: setup.eve)
    }

    @Test func usedCodesCountAndOldOnesDoNot() async throws {
        let store = MemoryLoginCodeStore()
        let setup = try Setup()
        func save(_ id: String) async -> Bool {
            let login = LoginCode(
                id: id, address: setup.ada, code: "1", lifetime: .seconds(60), attempts: 1)
            return await store.save(login, limit: 1, period: .milliseconds(200))
        }
        #expect(await save("a"))
        #expect(await store.redeem("1", id: "a", address: setup.ada))
        #expect(await !save("b"))
        try await Task.sleep(for: .milliseconds(250))
        #expect(await save("c"))
    }

    @Test func hostileInputNeverReachesTheStore() async throws {
        let setup = try Setup(store: UnreachableStore())
        let id = String(repeating: "a", count: 64)
        let codes = [
            "", "1234567", "123456789", "1234567a", "-1234567", "１２３４５６７８", "١٢٣٤٥٦٧٨", "1234567\u{0}",
            "' OR 1=1",
            "1234567\u{301}", String(repeating: "1", count: 100_000),
        ]
        for code in codes { #expect(await setup.isRefused(code, id: id, address: setup.ada)) }
        for id in ["", "\u{0}", id + "a", id.uppercased(), "' OR 1=1"] {
            #expect(await setup.isRefused("12345678", id: id, address: setup.ada))
        }
    }

    @Test func aMessageThatCannotBeSentIsAnError() async throws {
        let codes = LoginCodes(in: MemoryLoginCodeStore(), sender: BrokenSender()) { address, code in
            EmailMessage(to: address, subject: "", text: code, html: "")
        }
        let ada = try #require(EmailAddress("ada@example.com"))
        await #expect(throws: Failure.self) { try await codes.send(to: ada) }
    }
}
