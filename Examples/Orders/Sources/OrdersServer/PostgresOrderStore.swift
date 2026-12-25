import OrdersShared
import ZindariPostgres

struct PostgresOrderStore: OrderStore {
    static let migrations = [
        Migration(
            "orders",
            """
            CREATE TABLE orders (
                id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY, user_id text NOT NULL, title text NOT NULL
            )
            """,
            "CREATE INDEX orders_user_id ON orders (user_id, id)")
    ]

    let database: PostgresDatabase

    func orders(of user: String) async throws -> [Order] {
        let rows = try await database.query(
            "SELECT id, title FROM orders WHERE user_id = \(user) ORDER BY id")
        var orders: [Order] = []
        for try await (id, title) in rows.decode((Int64, String).self) {
            orders.append(Order(id: id, title: title))
        }
        return orders
    }

    func order(_ id: Int64, of user: String) async throws -> Order? {
        let rows = try await database.query(
            "SELECT title FROM orders WHERE id = \(id) AND user_id = \(user)")
        for try await title in rows.decode(String.self) { return Order(id: id, title: title) }
        return nil
    }

    func add(title: String, for user: String) async throws -> Order {
        let rows = try await database.query(
            "INSERT INTO orders (user_id, title) VALUES (\(user), \(title)) RETURNING id")
        for try await id in rows.decode(Int64.self) { return Order(id: id, title: title) }
        throw MissingRow()
    }

    func remove(_ id: Int64, of user: String) async throws -> Bool {
        let rows = try await database.query(
            "DELETE FROM orders WHERE id = \(id) AND user_id = \(user) RETURNING id")
        for try await _ in rows { return true }
        return false
    }
}

private struct MissingRow: Error {}
