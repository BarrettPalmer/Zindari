public import ZindariServer

/// Keeps login codes in PostgreSQL, so that several servers can share them. Pass `migration` to `migrate(_:)` first.
///
/// The table holds a hash of each code together with its address and identifier. A code alone is short enough to try every
/// one, but the identifier has 256 random bits and is not in the table either. So reading the table does not reveal codes.
public struct PostgresLoginCodeStore: LoginCodeStore {
    public static let migration = Migration(
        "zindari login codes",
        """
        CREATE TABLE zindari_login_codes (
            id_hash bytea PRIMARY KEY, code_hash bytea NOT NULL, address text NOT NULL, attempts bigint NOT NULL,
            begins_at timestamptz NOT NULL, ends_at timestamptz NOT NULL
        )
        """,
        "CREATE INDEX zindari_login_codes_address ON zindari_login_codes (address, begins_at)",
        "CREATE INDEX zindari_login_codes_begins_at ON zindari_login_codes (begins_at)")

    private let database: PostgresDatabase

    public init(_ database: PostgresDatabase) {
        self.database = database
    }

    public func save(_ login: LoginCode, limit: Int, period: Duration) async throws -> Bool {
        let (period, lifetime) = (period / .seconds(1), login.lifetime / .seconds(1))
        let address = login.address.text
        try await database.query(
            "DELETE FROM zindari_login_codes WHERE begins_at <= now() - make_interval(secs => \(period))")
        return try await database.transaction { transaction in
            // Requests for one address wait for each other here. Otherwise each could count before the others insert.
            // The first number belongs to Zindari. The lock ends with the transaction.
            try await transaction.query("SELECT pg_advisory_xact_lock(1701015137, hashtext(\(address)))")
            // A statement of its own, because a statement does not see what was inserted after it began.
            let rows = try await transaction.query(
                """
                INSERT INTO zindari_login_codes (id_hash, code_hash, address, attempts, begins_at, ends_at)
                SELECT sha256(convert_to(\(login.id), 'UTF8')),
                    sha256(convert_to(\(login.id) || ' ' || \(address) || ' ' || \(login.code), 'UTF8')),
                    \(address), \(login.attempts), now(), now() + make_interval(secs => \(lifetime))
                WHERE (
                    SELECT count(*) FROM zindari_login_codes
                    WHERE address = \(address) AND begins_at > now() - make_interval(secs => \(period))
                ) < \(limit)
                RETURNING true
                """)
            return try await !rows.collect().isEmpty
        }
    }

    public func redeem(_ code: String, id: String, address: EmailAddress) async throws -> Bool {
        // One statement, so guesses at the same time wait for each other, and each sees the attempts that are left.
        // How long comparing hashes takes tells nothing useful: a similar code has an entirely different hash.
        let rows = try await database.query(
            """
            UPDATE zindari_login_codes AS login
            SET attempts = CASE WHEN code_hash = guess.hash THEN 0 ELSE attempts - 1 END
            FROM (SELECT sha256(convert_to(\(id) || ' ' || \(address.text) || ' ' || \(code), 'UTF8')) AS hash) AS guess
            WHERE id_hash = sha256(convert_to(\(id), 'UTF8')) AND attempts > 0 AND ends_at > now()
            RETURNING code_hash = guess.hash
            """)
        for try await isRight in rows.decode(Bool.self) { return isRight }
        return false
    }
}
