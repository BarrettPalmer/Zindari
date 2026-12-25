import Foundation
import Testing
import ZindariPostgres
import ZindariServer

private struct Failure: Error, Equatable {}

/// Runs `body` with an empty schema of its own, so that tests can run at the same time. Scripts/with-database.sh provides the
/// address.
private func withDatabase(
    queryTimeLimit: Duration = .seconds(20), _ body: @Sendable (PostgresDatabase) async throws -> Void
) async throws {
    let address = try #require(ProcessInfo.processInfo.environment["ZINDARI_TEST_DATABASE"])
    let name = "test_" + UUID().uuidString.lowercased().replacing("-", with: "")
    try await PostgresDatabase.connect(to: address) { server in
        try await server.query(PostgresQuery(unsafeSQL: "CREATE DATABASE \(name)"))
        var parts = try #require(URLComponents(string: address))
        parts.path = "/" + name
        let result: Result<Void, any Error>
        do {
            try await PostgresDatabase.connect(
                to: try #require(parts.string), queryTimeLimit: queryTimeLimit, body)
            result = .success(())
        } catch {
            result = .failure(error)
        }
        try await server.query(PostgresQuery(unsafeSQL: "DROP DATABASE \(name) WITH (FORCE)"))
        try result.get()
    }
}

private func numbers(in database: PostgresDatabase) async throws -> [Int] {
    var numbers: [Int] = []
    for try await number in try await database.query("SELECT number FROM numbers ORDER BY number")
        .decode(Int.self)
    {
        numbers.append(number)
    }
    return numbers
}

private let table = Migration("numbers", "CREATE TABLE numbers (number bigint PRIMARY KEY)")

@Suite(.timeLimit(.minutes(1))) struct PostgresDatabaseTests {
    @Test func valuesCannotChangeAQuery() async throws {
        try await withDatabase { database in
            let hostile = "'; DROP TABLE x; -- \\ \" é 👩‍👩‍👧"
            for try await text in try await database.query("SELECT \(hostile)").decode(String.self) {
                #expect(text == hostile)
            }
        }
    }

    @Test func aTransactionKeepsEverythingOrNothing() async throws {
        try await withDatabase { database in
            try await database.migrate([table])
            try await database.transaction { transaction in
                try await transaction.query("INSERT INTO numbers VALUES (1)")
                try await transaction.query("INSERT INTO numbers VALUES (2)")
            }
            await #expect(throws: Failure()) {
                try await database.transaction { transaction in
                    try await transaction.query("INSERT INTO numbers VALUES (3)")
                    throw Failure()
                }
            }
            #expect(try await numbers(in: database) == [1, 2])
        }
    }

    @Test func aFailingCommandThrowsEvenIfItsRowsAreIgnored() async throws {
        try await withDatabase { database in
            try await database.migrate([table])
            try await database.query("INSERT INTO numbers VALUES (1)")
            await #expect(throws: PSQLError.self) {
                try await database.query("INSERT INTO numbers VALUES (1)")
            }
            #expect(try await numbers(in: database) == [1])
        }
    }

    @Test func migrationsRunOnceEvenWhenServersStartTogether() async throws {
        try await withDatabase { database in
            let first = Migration("first", "INSERT INTO numbers VALUES (1)")
            try await withThrowingTaskGroup(of: Void.self) { group in
                for _ in 0..<8 { group.addTask { try await database.migrate([table, first]) } }
                try await group.waitForAll()
            }
            try await database.migrate([table, first, Migration("second", "INSERT INTO numbers VALUES (2)")])
            #expect(try await numbers(in: database) == [1, 2])
        }
    }

    @Test func aFailedMigrationLeavesNothingBehind() async throws {
        try await withDatabase { database in
            let broken = Migration("broken", "CREATE TABLE half (a int)", "CREATE TABEL other (a int)")
            await #expect(throws: (any Error).self) { try await database.migrate([table, broken]) }
            try await database.migrate([table])
            #expect(try await numbers(in: database) == [])
            await #expect(throws: PSQLError.self) { try await database.query("SELECT * FROM half") }
        }
    }

    @Test func aSlowQueryIsStoppedAndTheConnectionsRemainUsable() async throws {
        try await withDatabase(queryTimeLimit: .milliseconds(300)) { database in
            let begin = ContinuousClock.now
            let query = Task { try await database.query("SELECT pg_sleep(30)").collect().count }
            try await Task.sleep(for: .milliseconds(100))
            query.cancel()
            await #expect(throws: (any Error).self) { try await query.value }
            for number in 0..<30 {
                let answer = try await database.query("SELECT \(number)").collect()
                #expect(try answer.first?.decode(Int.self) == number)
            }
            #expect(ContinuousClock.now - begin < .seconds(10))
        }
    }

    @Test func aMigrationMayTakeLonger() async throws {
        try await withDatabase(queryTimeLimit: .milliseconds(100)) { database in
            try await database.migrate([Migration("slow", "SELECT pg_sleep(0.4)")])
        }
    }

    @Test func aDatabaseThatCannotBeUsedIsReportedAtOnce() async throws {
        let address = try #require(ProcessInfo.processInfo.environment["ZINDARI_TEST_DATABASE"])
        var parts = try #require(URLComponents(string: address))
        parts.password = "wrong"
        let wrong = try #require(parts.string)
        await #expect(throws: (any Error).self) {
            try await PostgresDatabase.connect(to: wrong) { _ in Issue.record("must not run") }
        }
        // The test server has no certificate, so an encrypted connection must fail instead of continuing without.
        parts.password = URLComponents(string: address)?.password
        parts.query = nil
        let encrypted = try #require(parts.string)
        await #expect(throws: (any Error).self) {
            try await PostgresDatabase.connect(to: encrypted) { _ in Issue.record("must not run") }
        }
    }
}

@Suite(.timeLimit(.minutes(1))) struct PostgresSessionStoreTests {
    @Test func savesFindsAndRemoves() async throws {
        try await withDatabase { database in
            try await database.migrate([PostgresSessionStore.migration])
            let store = PostgresSessionStore(database)
            try await store.save(session: "one", user: "Ada é'", lifetime: .seconds(60))
            try await store.save(session: "two", user: "Grace", lifetime: .seconds(60))
            #expect(try await store.user(ofSession: "one") == "Ada é'")
            #expect(try await store.user(ofSession: "three") == nil)
            try await store.remove(session: "one")
            #expect(try await store.user(ofSession: "one") == nil)
            #expect(try await store.user(ofSession: "two") == "Grace")
        }
    }

    @Test func sessionsEndAndAreCleanedUp() async throws {
        try await withDatabase { database in
            try await database.migrate([PostgresSessionStore.migration])
            let store = PostgresSessionStore(database)
            try await store.save(session: "old", user: "Ada", lifetime: .milliseconds(50))
            try await Task.sleep(for: .milliseconds(100))
            #expect(try await store.user(ofSession: "old") == nil)
            try await store.save(session: "new", user: "Ada", lifetime: .seconds(60))
            let count = try await database.query("SELECT count(*) FROM zindari_sessions").collect()
            #expect(try count.first?.decode(Int.self) == 1)
        }
    }

    @Test func theTableDoesNotContainIdentifiers() async throws {
        try await withDatabase { database in
            try await database.migrate([PostgresSessionStore.migration])
            try await PostgresSessionStore(database).save(
                session: "identifier", user: "Ada", lifetime: .seconds(60))
            let rows = try await database.query("SELECT s::text FROM zindari_sessions s").collect()
            let row = try #require(try rows.first?.decode(String.self))
            // The bytes would be shown in hexadecimal digits.
            #expect(
                row.contains("Ada") && !row.contains("identifier") && !row.contains("6964656e746966696572"))
        }
    }
}
