import Foundation
import OrdersShared
import Testing
import ZindariPostgres

@testable import OrdersServer

enum StoreKind: CaseIterable, Sendable { case memory, postgres }

/// Every store has to pass the same tests, because the application cannot tell them apart.
private func withStore(_ kind: StoreKind, _ body: @Sendable (any OrderStore) async throws -> Void)
    async throws
{
    switch kind {
    case .memory: try await body(MemoryOrderStore())
    case .postgres:
        let address = try #require(ProcessInfo.processInfo.environment["ZINDARI_TEST_DATABASE"])
        try await PostgresDatabase.connect(to: address) { database in
            try await database.migrate(PostgresOrderStore.migrations)
            try await body(PostgresOrderStore(database: database))
        }
    }
}

@Suite(.timeLimit(.minutes(1))) struct OrderStoreTests {
    @Test(arguments: StoreKind.allCases) func keepsOrdersInTheirSequence(kind: StoreKind) async throws {
        let user = UUID().uuidString
        try await withStore(kind) { store in
            #expect(try await store.orders(of: user) == [])
            let titles = ["Tea", "'); DROP TABLE orders; --", "é 👩‍👩‍👧 \\ \"", "Tea"]
            var orders: [Order] = []
            for title in titles { orders.append(try await store.add(title: title, for: user)) }
            #expect(orders.map(\.title) == titles)
            #expect(Set(orders.map(\.id)).count == titles.count)
            #expect(try await store.orders(of: user) == orders)
            #expect(try await store.order(orders[2].id, of: user) == orders[2])
        }
    }

    @Test(arguments: StoreKind.allCases) func removesOneOrderOnce(kind: StoreKind) async throws {
        let user = UUID().uuidString
        try await withStore(kind) { store in
            let first = try await store.add(title: "First", for: user)
            let second = try await store.add(title: "Second", for: user)
            #expect(try await store.remove(first.id, of: user))
            #expect(try await !store.remove(first.id, of: user))
            #expect(try await store.order(first.id, of: user) == nil)
            #expect(try await store.orders(of: user) == [second])
        }
    }

    @Test(arguments: StoreKind.allCases) func neverReachesOrdersOfAnotherUser(kind: StoreKind) async throws {
        let (user, stranger) = (UUID().uuidString, UUID().uuidString)
        try await withStore(kind) { store in
            let order = try await store.add(title: "Private", for: user)
            #expect(try await store.orders(of: stranger) == [])
            #expect(try await store.order(order.id, of: stranger) == nil)
            #expect(try await !store.remove(order.id, of: stranger))
            #expect(try await store.orders(of: user) == [order])
        }
    }
}

@Suite struct SettingsTests {
    @Test func defaultsAreSafe() throws {
        let settings = try Settings(environment: ["WEB_FILES": "web", "EMAIL_DELIVERY": "log"])
        #expect(settings.host == "127.0.0.1" && !settings.allowsHTTP && settings.database == nil)
    }

    @Test(arguments: [
        ["WEB_FILES": nil], ["WEB_FILES": ""], ["PORT": "0"], ["PORT": "80a"], ["ALLOW_HTTP": "yes"],
        ["EMAIL_DELIVERY": nil], ["EMAIL_DELIVERY": ""], ["EMAIL_DELIVERY": "true"],
    ])
    func wrongValuesAreRefused(changes: [String: String?]) {
        var environment = ["WEB_FILES": "web", "EMAIL_DELIVERY": "log"]
        for (name, value) in changes { environment[name] = value }
        #expect(throws: SettingsError.self) { try Settings(environment: environment) }
    }

    @Test func withoutEmailTheReasonIsGiven() {
        #expect {
            try Settings(environment: ["WEB_FILES": "web"])
        } throws: { "\($0)".contains("EMAIL_DELIVERY=log") }
    }
}
