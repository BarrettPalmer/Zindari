import OrdersShared
import ZindariHummingbird
import ZindariServer

/// Keeps orders in memory. A real application would use a database here, and check who sends each request.
private actor OrderStore {
    private(set) var orders: [Order] = []
    private var lastID: Int64 = 0

    func add(title: String) -> Order {
        lastID += 1
        let order = Order(id: lastID, title: title)
        orders.append(order)
        return order
    }

    func order(_ id: Int64) throws -> Order {
        guard let order = orders.first(where: { $0.id == id }) else {
            throw RequestError(.notFound, "This order does not exist any more.")
        }
        return order
    }

    func remove(_ id: Int64) -> Bool {
        let count = orders.count
        orders.removeAll { $0.id == id }
        return orders.count < count
    }
}

private func page(title: String, for request: Request, _ data: StartData) throws -> Response {
    try Response(title: title, at: request.address, data: data) { address, start in
        OrdersApp(address: address, client: .inactive, start: start)
    }
}

private func handlers(for store: OrderStore) -> [Handler] {
    [
        Handler(.get, homePage) { request in
            try page(title: "Orders", for: request, StartData(orders: await store.orders))
        },
        Handler(.get, orderPage) { request, id in
            try page(title: "Order \(id)", for: request, StartData(order: try await store.order(id)))
        },
        Handler(listOrders) { _ in await store.orders },
        Handler(findOrder) { call in try await store.order(call.values) },
        Handler(createOrder) { call in
            let title = call.input.title
            guard title.contains(where: { !$0.isWhitespace }), title.count <= 100 else {
                throw RequestError(.unprocessableContent, "A title needs 1 to 100 characters.")
            }
            return await store.add(title: title)
        },
        Handler(deleteOrder) { call in
            guard await store.remove(call.values) else {
                throw RequestError(.notFound, "This order does not exist any more.")
            }
            return Nothing()
        },
    ]
}

/// Usage: `OrdersServer <folder with the web build> <port>`
@main
struct Main {
    static func main() async throws {
        guard CommandLine.arguments.count == 3, let port = Int(CommandLine.arguments[2]) else {
            return print("Usage: OrdersServer <folder with the web build> <port>")
        }
        let application = ServerApplication(
            handlers(for: OrderStore()), files: try SiteFiles(contentsOf: CommandLine.arguments[1])
        ) { error, request in
            print("Request \(request.id) failed: \(error)")
        }
        try await application.serve(port: port)
    }
}
