import Testing
import ZindariPostgres
import ZindariServer

/// The stores that have to behave the same.
enum StoreKind: CaseIterable {
    case memory, postgres
}

private func withSessionStore(
    _ kind: StoreKind, _ body: @Sendable (any SessionStore) async throws -> Void
) async throws {
    switch kind {
    case .memory: try await body(MemorySessionStore())
    case .postgres:
        try await withDatabase { database in
            try await database.migrate(PostgresSessionStore.migrations)
            try await body(PostgresSessionStore(database))
        }
    }
}

private func save(_ sessions: [String], of user: String, in store: any SessionStore) async throws {
    for id in sessions {
        try await store.save(session: id, user: user, lifetime: .seconds(60))
    }
}

/// Those of `sessions` that still work.
private func remaining(_ sessions: [String], in store: any SessionStore) async throws -> [String] {
    var remaining: [String] = []
    for id in sessions where try await store.user(ofSession: id) != nil {
        remaining.append(id)
    }
    return remaining
}

@Suite(.timeLimit(.minutes(1))) struct SessionStoreTests {
    @Test(arguments: StoreKind.allCases)
    func allSessionsOfOneUserEnd(kind: StoreKind) async throws {
        try await withSessionStore(kind) { store in
            try await save(["one", "two"], of: "Ada é'", in: store)
            // Names that differ only a little belong to other users.
            try await save(["three"], of: "ada é'", in: store)
            try await save(["four"], of: "Ada é' ", in: store)
            try await store.removeSessions(ofUser: "Ada é'", except: nil)
            #expect(try await remaining(["one", "two", "three", "four"], in: store) == ["three", "four"])
            try await save(["five"], of: "Ada é'", in: store)
            #expect(try await store.user(ofSession: "five") == "Ada é'")
        }
    }

    @Test(arguments: StoreKind.allCases)
    func theExceptedSessionStays(kind: StoreKind) async throws {
        try await withSessionStore(kind) { store in
            try await save(["one", "two", "three"], of: "Ada", in: store)
            try await save(["four"], of: "Grace", in: store)
            try await store.removeSessions(ofUser: "Ada", except: "two")
            #expect(try await remaining(["one", "two", "three", "four"], in: store) == ["two", "four"])
            // Excepting a session of another user does not save those of this one.
            try await store.removeSessions(ofUser: "Ada", except: "four")
            #expect(try await remaining(["two", "four"], in: store) == ["four"])
        }
    }

    @Test(arguments: StoreKind.allCases)
    func nothingHappensForAnUnknownUser(kind: StoreKind) async throws {
        try await withSessionStore(kind) { store in
            try await store.removeSessions(ofUser: "Ada", except: nil)
            try await save(["one"], of: "Ada", in: store)
            for user in ["Grace", "", "%", "' OR 1=1 --"] {
                try await store.removeSessions(ofUser: user, except: nil)
                try await store.removeSessions(ofUser: user, except: "one")
            }
            #expect(try await remaining(["one"], in: store) == ["one"])
        }
    }

    @Test(arguments: StoreKind.allCases)
    func callsAtTheSameTime(kind: StoreKind) async throws {
        try await withSessionStore(kind) { store in
            let old = (0..<50).map { "old \($0)" }
            let new = (0..<50).map { "new \($0)" }
            try await save(old, of: "Ada", in: store)
            try await save(["other"], of: "Grace", in: store)
            // Logins and removals meet. What was saved before has to end; what is saved meanwhile may stay.
            try await withThrowingTaskGroup(of: Void.self) { group in
                for id in new {
                    group.addTask { try await save([id], of: "Ada", in: store) }
                    group.addTask { try await store.removeSessions(ofUser: "Ada", except: nil) }
                }
                try await group.waitForAll()
            }
            #expect(try await remaining(old + ["other"], in: store) == ["other"])
            // A login after the calls is not touched by them.
            try await save(["later"], of: "Ada", in: store)
            #expect(try await remaining(["later"], in: store) == ["later"])
            try await store.removeSessions(ofUser: "Ada", except: nil)
            #expect(try await remaining(new + ["later"], in: store) == [])
        }
    }

    @Test func theNewMigrationReachesADatabaseWithTheOlderOnes() async throws {
        try await withDatabase { database in
            let older = [PostgresSessionStore.migration, PostgresLoginCodeStore.migration]
            try await database.migrate(older)
            let store = PostgresSessionStore(database)
            try await save(["one"], of: "Ada", in: store)
            try await save(["two"], of: "Grace", in: store)

            try await database.migrate(PostgresSessionStore.migrations + [PostgresLoginCodeStore.migration])
            let indexes = try await database.query(
                "SELECT count(*) FROM pg_indexes WHERE indexname = 'zindari_sessions_user_id'"
            ).collect()
            #expect(try indexes.first?.decode(Int.self) == 1)
            #expect(try await remaining(["one", "two"], in: store) == ["one", "two"])
            try await store.removeSessions(ofUser: "Ada", except: nil)
            #expect(try await remaining(["one", "two"], in: store) == ["two"])
            // Starting again changes nothing.
            try await database.migrate(PostgresSessionStore.migrations)
        }
    }
}
