import Foundation
import Logging
import NIOSSL
import PostgresNIO

/// An address such as `postgres://name:password@host:5432/database`, as hosting providers give it.
///
/// Connections are encrypted and the server's certificate is checked, unless the address ends in `?sslmode=disable`.
struct DatabaseAddress {
    let host: String
    let port: Int
    let user: String
    let password: String?
    let database: String
    let isEncrypted: Bool

    init(_ text: String) throws(DatabaseAddressError) {
        guard let parts = URLComponents(string: text), ["postgres", "postgresql"].contains(parts.scheme)
        else {
            throw DatabaseAddressError("It must start with postgres://")
        }
        guard let host = parts.host, !host.isEmpty, let user = parts.user, !user.isEmpty else {
            throw DatabaseAddressError("It needs a user and a host")
        }
        let database = String(parts.path.dropFirst())
        guard !database.isEmpty, !database.contains("/") else {
            throw DatabaseAddressError("It needs the name of one database")
        }
        var isEncrypted = true
        for item in parts.queryItems ?? [] {
            switch (item.name, item.value) {
            case ("sslmode", "disable"): isEncrypted = false
            case ("sslmode", "require"), ("sslmode", "verify-full"): isEncrypted = true
            case ("sslmode", _): throw DatabaseAddressError("sslmode must be verify-full, require or disable")
            default: throw DatabaseAddressError("The option \(item.name) is unknown")
            }
        }
        self.host = host
        self.port = parts.port ?? 5432
        self.user = user
        self.password = parts.password
        self.database = database
        self.isEncrypted = isEncrypted
    }

    var configuration: PostgresClient.Configuration {
        PostgresClient.Configuration(
            host: host, port: port, username: user, password: password, database: database,
            tls: isEncrypted ? .require(.makeClientConfiguration()) : .disable)
    }

    /// Connects once and disconnects. The shared connections would retry a wrong password instead of reporting it.
    func check(logger: Logger) async throws {
        let configuration = PostgresConnection.Configuration(
            host: host, port: port, username: user, password: password, database: database,
            tls: isEncrypted
                ? .require(try NIOSSLContext(configuration: .makeClientConfiguration())) : .disable)
        try await PostgresConnection.connect(configuration: configuration, id: 0, logger: logger).close()
    }
}

/// Never contains the address, because that has the password in it.
public struct DatabaseAddressError: Error, Equatable, CustomStringConvertible {
    public let description: String

    init(_ problem: String) {
        description = "The address of the database is not valid. \(problem)."
    }
}
