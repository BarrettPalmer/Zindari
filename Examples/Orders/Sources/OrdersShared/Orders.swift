import ZindariRouter

public let homePage = Route("/")
public let orderPage = Route("/orders/{id}", Int64.self)

public let listOrders = Endpoint(.get, Route("/api/orders"), response: [Order].self)
public let findOrder = Endpoint(.get, Route("/api/orders/{id}", Int64.self), response: Order.self)
public let createOrder = Endpoint(.post, Route("/api/orders"), request: NewOrder.self, response: Order.self)
public let deleteOrder = Endpoint(.delete, Route("/api/orders/{id}", Int64.self), response: Nothing.self)

public struct NewOrder: ModelObject {
    public let title: String

    public init(title: String) {
        self.title = title
    }

    public init(from object: JSONObject) throws(JSONError) {
        title = try object.read("title")
    }

    public func write(to object: inout JSONObject) {
        object.write(title, as: "title")
    }
}

public struct Order: ModelObject, Equatable, Sendable {
    public let id: Int64
    public let title: String

    public init(id: Int64, title: String) {
        self.id = id
        self.title = title
    }

    public init(from object: JSONObject) throws(JSONError) {
        id = try object.read("id")
        title = try object.read("title")
    }

    public func write(to object: inout JSONObject) {
        object.write(id, as: "id")
        object.write(title, as: "title")
    }
}

/// What a page shows first. The server sends it with the page.
public struct StartData: ModelObject {
    public let orders: [Order]?
    public let order: Order?

    public init(orders: [Order]? = nil, order: Order? = nil) {
        self.orders = orders
        self.order = order
    }

    public init(from object: JSONObject) throws(JSONError) {
        orders = try object.read("orders")
        order = try object.read("order")
    }

    public func write(to object: inout JSONObject) {
        object.write(orders, as: "orders")
        object.write(order, as: "order")
    }
}
