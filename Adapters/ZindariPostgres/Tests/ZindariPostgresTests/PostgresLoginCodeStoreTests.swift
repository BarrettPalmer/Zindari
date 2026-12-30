import Foundation
import Testing
import ZindariPostgres
import ZindariServer

/// Runs `body` with a store and an address that no other test uses. Scripts/with-database.sh provides the database.
private func withStore(
    _ body: @Sendable (PostgresLoginCodeStore, EmailAddress, PostgresDatabase) async throws -> Void
) async throws {
    let server = try #require(ProcessInfo.processInfo.environment["ZINDARI_TEST_DATABASE"])
    let address = try #require(EmailAddress("\(UUID().uuidString)@example.com"))
    try await PostgresDatabase.connect(to: server) { database in
        try await database.migrate([PostgresLoginCodeStore.migration])
        try await body(PostgresLoginCodeStore(database), address, database)
    }
}

private func login(
    _ address: EmailAddress, lifetime: Duration = .seconds(60), attempts: Int = 5
) -> LoginCode {
    LoginCode(
        id: UUID().uuidString, address: address, code: "12345678", lifetime: lifetime, attempts: attempts)
}

/// How many of `count` calls at the same time return `true`.
private func successes(of count: Int, _ body: @escaping @Sendable () async throws -> Bool) async throws -> Int
{
    try await withThrowingTaskGroup(of: Bool.self) { group in
        for _ in 0..<count { group.addTask { try await body() } }
        return try await group.reduce(0) { $0 + ($1 ? 1 : 0) }
    }
}

@Suite(.timeLimit(.minutes(1))) struct PostgresLoginCodeStoreTests {
    @Test func aCodeWorksOnceEvenInParallel() async throws {
        try await withStore { store, address, _ in
            let login = login(address)
            #expect(try await store.save(login, limit: 5, period: .seconds(3600)))
            let count = try await successes(of: 30) {
                try await store.redeem(login.code, id: login.id, address: address)
            }
            #expect(count == 1)
        }
    }

    @Test func parallelGuessesDoNotGetMoreAttempts() async throws {
        try await withStore { store, address, _ in
            // Several rounds, because a mistake here would show only when guesses really meet.
            for _ in 0..<20 {
                let login = login(address)
                #expect(try await store.save(login, limit: 100, period: .seconds(3600)))
                let count = try await successes(of: 5) {
                    try await store.redeem("00000000", id: login.id, address: address)
                }
                #expect(count == 0)
                #expect(try await !store.redeem(login.code, id: login.id, address: address))
            }
        }
    }

    @Test func fourMistakesAreAllowed() async throws {
        try await withStore { store, address, _ in
            let login = login(address)
            let stranger = try #require(EmailAddress("stranger@example.com"))
            #expect(try await store.save(login, limit: 5, period: .seconds(3600)))
            #expect(try await !store.redeem(login.code, id: "another", address: address))
            for _ in 0..<3 {
                #expect(try await !store.redeem("' OR 1=1", id: login.id, address: address))
            }
            #expect(try await !store.redeem(login.code, id: login.id, address: stranger))
            #expect(try await store.redeem(login.code, id: login.id, address: address))
        }
    }

    @Test func aCodeEnds() async throws {
        try await withStore { store, address, _ in
            let login = login(address, lifetime: .milliseconds(50))
            #expect(try await store.save(login, limit: 5, period: .seconds(3600)))
            try await Task.sleep(for: .milliseconds(100))
            #expect(try await !store.redeem(login.code, id: login.id, address: address))
        }
    }

    @Test func requestsAtTheSameTimeRespectTheLimit() async throws {
        try await withStore { store, address, _ in
            let count = try await successes(of: 30) {
                try await store.save(login(address), limit: 5, period: .seconds(3600))
            }
            #expect(count == 5)
            let another = try #require(EmailAddress("other-\(address)"))
            #expect(try await store.save(login(another), limit: 5, period: .seconds(3600)))
        }
    }

    @Test func usedCodesCountAndOldOnesAreRemoved() async throws {
        try await withStore { store, address, database in
            let first = login(address)
            #expect(try await store.save(first, limit: 1, period: .seconds(3600)))
            #expect(try await store.redeem(first.code, id: first.id, address: address))
            #expect(try await !store.save(login(address), limit: 1, period: .seconds(3600)))
            try await database.query(
                "UPDATE zindari_login_codes SET begins_at = now() - interval '2 hours' WHERE address = \(address.text)"
            )
            #expect(try await store.save(login(address), limit: 1, period: .seconds(3600)))
            let rows = try await database.query(
                "SELECT count(*) FROM zindari_login_codes WHERE address = \(address.text)"
            ).collect()
            #expect(try rows.first?.decode(Int.self) == 1)
        }
    }

    @Test func theTableContainsNeitherCodesNorIdentifiers() async throws {
        try await withStore { store, address, database in
            let login = login(address)
            #expect(try await store.save(login, limit: 5, period: .seconds(3600)))
            let rows = try await database.query(
                """
                SELECT login::text, code_hash = sha256(convert_to(\(login.code), 'UTF8'))
                    OR code_hash = sha256(convert_to(\(address.text) || ' ' || \(login.code), 'UTF8'))
                FROM zindari_login_codes AS login WHERE address = \(address.text)
                """
            ).collect()
            let (row, canBeGuessed) = try #require(try rows.first?.decode((String, Bool).self))
            #expect(row.contains(address.text) && !canBeGuessed)
            for secret in [login.id, login.code] {
                // Bytes are shown in hexadecimal digits.
                let digits = secret.utf8.map { String($0, radix: 16) }.joined()
                #expect(!row.contains(secret) && !row.contains(digits))
            }
        }
    }
}
