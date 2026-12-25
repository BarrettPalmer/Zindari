/// One change to the structure of the database. Never edit one that has been used; add another.
public struct Migration: Sendable {
    public let name: String
    let statements: [String]

    /// `name` identifies the change forever. Each of the `statements` is one SQL command.
    public init(_ name: String, _ statements: String...) {
        self.name = name
        self.statements = statements
    }
}

extension PostgresDatabase {
    /// Makes the changes that this database does not have yet, in order. All of them succeed, or none does.
    ///
    /// Several servers may call this when they start: the others wait for the first one.
    public func migrate(_ migrations: [Migration]) async throws {
        try await transaction { transaction in
            // A change to a large table may take longer than a query of a request.
            try await transaction.query("SET LOCAL statement_timeout = 0")
            // A number that only Zindari uses. The lock ends with the transaction.
            try await transaction.query("SELECT pg_advisory_xact_lock(7305808869229538401)")
            try await transaction.query(
                "CREATE TABLE IF NOT EXISTS zindari_migrations (name text PRIMARY KEY, made_at timestamptz DEFAULT now())"
            )
            var finished: Set<String> = []
            for try await name in try await transaction.query("SELECT name FROM zindari_migrations")
                .decode(String.self)
            {
                finished.insert(name)
            }
            for migration in migrations where finished.insert(migration.name).inserted {
                for statement in migration.statements {
                    try await transaction.query(PostgresQuery(unsafeSQL: statement))
                }
                try await transaction.query(
                    "INSERT INTO zindari_migrations (name) VALUES (\(migration.name))")
            }
        }
    }
}
