import OrdersShared
import ZindariServer

private let missingOrder = RequestError(.notFound, "This order does not exist any more.")

private func page(title: String, for request: Request, _ data: StartData) throws -> Response {
    try Response(title: title, at: request.address, data: data) { address, start in
        OrdersApp(address: address, client: .inactive, start: start)
    }
}

/// Text between 1 and `limit` characters that somebody can see.
private func check(_ text: String, name: String, limit: Int) throws -> String {
    guard text.contains(where: { !$0.isWhitespace }), text.count <= limit, !text.contains("\0") else {
        throw RequestError(.unprocessableContent, "\(name) needs 1 to \(limit) characters.")
    }
    return text
}

func pageHandlers(for store: any OrderStore) -> [Handler] {
    [
        Handler(.get, homePage) { request in
            guard let user = try await request.session.user() else {
                return try page(title: "Log in", for: request, StartData())
            }
            let orders = try await store.orders(of: user)
            return try page(title: "Orders", for: request, StartData(user: user, orders: orders))
        },
        Handler(.get, orderPage) { request, id in
            guard let user = try await request.session.user() else {
                return try page(title: "Log in", for: request, StartData())
            }
            guard let order = try await store.order(id, of: user) else { throw missingOrder }
            return try page(title: "Order \(id)", for: request, StartData(user: user, order: order))
        },
    ]
}

func endpointHandlers(for store: any OrderStore) -> [Handler] {
    [
        // An example only: it believes every name. A real application checks a password or a passkey here.
        Handler(logIn) { call in
            try await call.request.session.logIn(as: check(call.input.name, name: "A name", limit: 50))
            return Nothing()
        },
        Handler(logOut) { call in
            try await call.request.session.logOut()
            return Nothing()
        },
        Handler(listOrders) { call in try await store.orders(of: call.request.session.requireUser()) },
        Handler(findOrder) { call in
            let user = try await call.request.session.requireUser()
            guard let order = try await store.order(call.values, of: user) else { throw missingOrder }
            return order
        },
        Handler(createOrder) { call in
            let user = try await call.request.session.requireUser()
            return try await store.add(title: check(call.input.title, name: "A title", limit: 100), for: user)
        },
        Handler(deleteOrder) { call in
            let user = try await call.request.session.requireUser()
            guard try await store.remove(call.values, of: user) else { throw missingOrder }
            return Nothing()
        },
    ]
}
