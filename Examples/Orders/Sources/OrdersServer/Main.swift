import Foundation
import ZindariHummingbird
import ZindariPostgres
import ZindariServer

@main
struct Main {
    static func main() async throws {
        let settings = try Settings(environment: ProcessInfo.processInfo.environment)
        guard let address = settings.database else {
            print("DATABASE_URL is not set, so orders are kept in memory only")
            return try await serve(
                settings, orders: MemoryOrderStore(), sessions: MemorySessionStore(),
                codes: MemoryLoginCodeStore())
        }
        try await PostgresDatabase.connect(to: address) { database in
            try await database.migrate(
                [PostgresSessionStore.migration, PostgresLoginCodeStore.migration]
                    + PostgresOrderStore.migrations)
            try await serve(
                settings, orders: PostgresOrderStore(database: database),
                sessions: PostgresSessionStore(database), codes: PostgresLoginCodeStore(database))
        }
    }

    /// Neither the pages nor the endpoints know which stores they use.
    private static func serve(
        _ settings: Settings, orders: any OrderStore, sessions: any SessionStore,
        codes: any LoginCodeStore
    ) async throws {
        let sender: any EmailSender
        switch settings.emailDelivery {
        case .log:
            print("Login codes are written to this log. Never use this setting for real users")
            sender = LogEmailSender()
        }
        let logins = loginHandlers(with: LoginCodes(in: codes, sender: sender, compose: loginEmail))
        let application = ServerApplication(
            pageHandlers(for: orders) + endpointHandlers(for: orders) + logins,
            files: try SiteFiles(contentsOf: settings.files),
            middleware: settings.loginLimits.middleware + [
                .sessions(in: sessions, isSecure: !settings.allowsHTTP)
            ]
        ) { error, request in
            print("Request \(request.id) failed: \(String(reflecting: error))")
        }
        try await application.serve(host: settings.host, port: settings.port)
    }
}
