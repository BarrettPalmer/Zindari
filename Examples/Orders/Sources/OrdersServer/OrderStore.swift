import OrdersShared

/// Keeps the orders of all users. Every call names the user, so no query can forget whose orders it may touch.
protocol OrderStore: Sendable {
    func orders(of user: String) async throws -> [Order]
    func order(_ id: Int64, of user: String) async throws -> Order?
    func add(title: String, for user: String) async throws -> Order
    /// Returns `false` if the user has no such order.
    func remove(_ id: Int64, of user: String) async throws -> Bool
}

/// Keeps orders until the process ends.
actor MemoryOrderStore: OrderStore {
    private var orders: [(user: String, order: Order)] = []
    private var lastID: Int64 = 0

    func orders(of user: String) -> [Order] {
        orders.filter { $0.user == user }.map(\.order)
    }

    func order(_ id: Int64, of user: String) -> Order? {
        orders.first { $0.user == user && $0.order.id == id }?.order
    }

    func add(title: String, for user: String) -> Order {
        lastID += 1
        let order = Order(id: lastID, title: title)
        orders.append((user, order))
        return order
    }

    func remove(_ id: Int64, of user: String) -> Bool {
        let count = orders.count
        orders.removeAll { $0.user == user && $0.order.id == id }
        return orders.count < count
    }
}
