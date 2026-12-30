public import ZindariServer

/// Keeps sessions in PostgreSQL, so that they outlive a restart and several servers can share them. Pass `migrations` to
/// `migrate(_:)` first.
///
/// The table holds only a hash of each identifier. Whoever reads the table cannot use it to log in.
public struct PostgresSessionStore: SessionStore {
    /// Every change to the table, in order.
    public static let migrations = [
        migration,
        // Without it, ending the sessions of a user reads the whole table.
        Migration(
            "zindari sessions by user", "CREATE INDEX zindari_sessions_user_id ON zindari_sessions (user_id)"),
    ]

    /// Only the table. Use `migrations`, which also has what was added later.
    public static let migration = Migration(
        "zindari sessions",
        "CREATE TABLE zindari_sessions (id_hash bytea PRIMARY KEY, user_id text NOT NULL, ends_at timestamptz NOT NULL)",
        "CREATE INDEX zindari_sessions_ends_at ON zindari_sessions (ends_at)")

    private let database: PostgresDatabase

    public init(_ database: PostgresDatabase) {
        self.database = database
    }

    public func user(ofSession id: String) async throws -> String? {
        let rows = try await database.query(
            """
            SELECT user_id FROM zindari_sessions
            WHERE id_hash = sha256(convert_to(\(id), 'UTF8')) AND ends_at > now()
            """)
        for try await user in rows.decode(String.self) { return user }
        return nil
    }

    public func save(session id: String, user: String, lifetime: Duration) async throws {
        try await database.query("DELETE FROM zindari_sessions WHERE ends_at <= now()")
        let seconds = Double(lifetime.components.seconds) + Double(lifetime.components.attoseconds) / 1e18
        try await database.query(
            """
            INSERT INTO zindari_sessions (id_hash, user_id, ends_at)
            VALUES (sha256(convert_to(\(id), 'UTF8')), \(user), now() + make_interval(secs => \(seconds)))
            """)
    }

    public func remove(session id: String) async throws {
        try await database.query(
            "DELETE FROM zindari_sessions WHERE id_hash = sha256(convert_to(\(id), 'UTF8'))")
    }

    public func removeSessions(ofUser user: String, except id: String?) async throws {
        // Ended sessions are left to `save`, so that the two statements do not wait for each other's rows.
        try await database.query(
            """
            DELETE FROM zindari_sessions
            WHERE user_id = \(user) AND ends_at > now()
                AND id_hash IS DISTINCT FROM sha256(convert_to(\(id), 'UTF8'))
            """)
    }
}
