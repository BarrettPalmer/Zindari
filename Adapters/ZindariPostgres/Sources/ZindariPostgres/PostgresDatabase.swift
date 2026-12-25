import Logging
@_exported import PostgresNIO
import ZindariServer

/// Connections to one PostgreSQL database, which requests share.
///
/// Values in a query, as in `"SELECT * FROM orders WHERE id = \(id)"`, are sent apart from its text. They cannot change
/// what the query does.
public struct PostgresDatabase: Sendable {
    private let client: PostgresClient
    private let logger: Logger

    /// Connects, runs `body` and closes all connections, whether `body` succeeds or not. Fails at once if the database cannot
    /// be used.
    ///
    /// PostgreSQL stops a query after `queryTimeLimit`. Cancelling a request does not stop its queries, so choose less than the
    /// time limit of the `ServerApplication`.
    ///
    /// `address` has the form `postgres://name:password@host/database`. It is a secret, so read it from the environment.
    public static func connect<Result: Sendable>(
        to address: String, maximumConnections: Int = 20, queryTimeLimit: Duration = .seconds(20),
        _ body: @Sendable (PostgresDatabase) async throws -> Result
    ) async throws -> Result {
        let address = try DatabaseAddress(address)
        var configuration = address.configuration
        configuration.options.maximumConnections = maximumConnections
        let milliseconds = max(1, Int(queryTimeLimit / .milliseconds(1)))
        configuration.options.additionalStartupParameters = [("statement_timeout", "\(milliseconds)")]
        // The driver's messages can contain queries. Errors reach the caller anyway.
        let logger = Logger(label: "zindari.postgres") { _ in SwiftLogNoOpLogHandler() }
        try await address.check(logger: logger)
        let database = PostgresDatabase(
            client: PostgresClient(configuration: configuration, backgroundLogger: logger), logger: logger)
        return try await withThrowingTaskGroup(of: Void.self) { group in
            group.addTask { await database.client.run() }
            defer { group.cancelAll() }
            return try await body(database)
        }
    }

    /// The rows arrive while they are read. Read them all, or stop with an error.
    @discardableResult
    public func query(_ query: PostgresQuery) async throws -> PostgresRowSequence {
        try await client.query(query, logger: logger)
    }

    /// Either everything that `body` changes through its connection remains, or nothing if it throws.
    public func transaction<Result: Sendable>(
        _ body: (PostgresTransaction) async throws -> Result
    ) async throws -> Result {
        do {
            return try await client.withTransaction(logger: logger) { connection in
                try await body(PostgresTransaction(connection: connection, logger: logger))
            }
        } catch let error as PostgresTransactionError {
            // The application's own error says more than the wrapper around it.
            throw error.closureError ?? error
        }
    }
}

/// The connection of one transaction.
public struct PostgresTransaction {
    let connection: PostgresConnection
    let logger: Logger

    @discardableResult
    public func query(_ query: PostgresQuery) async throws -> PostgresRowSequence {
        try await connection.query(query, logger: logger)
    }
}
