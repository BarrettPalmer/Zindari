import ZindariRouter

public let homePage = Route("/")
public let orderPage = Route("/orders/{id}", Int64.self)

public let listOrders = Endpoint(.get, Route("/api/orders"), response: [Order].self)
public let findOrder = Endpoint(.get, Route("/api/orders/{id}", Int64.self), response: Order.self)
public let createOrder = Endpoint(.post, Route("/api/orders"), request: NewOrder.self, response: Order.self)
public let deleteOrder = Endpoint(.delete, Route("/api/orders/{id}", Int64.self), response: Nothing.self)

public let logIn = Endpoint(.post, Route("/api/session"), request: Login.self, response: Nothing.self)
public let logOut = Endpoint(.delete, Route("/api/session"), response: Nothing.self)

public struct Login: ModelObject {
    public let name: String

    public init(name: String) {
        self.name = name
    }

    public init(from object: JSONObject) throws(JSONError) {
        name = try object.read("name")
    }

    public func write(to object: inout JSONObject) {
        object.write(name, as: "name")
    }
}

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
    /// Who is logged in, if anybody.
    public let user: String?
    public let orders: [Order]?
    public let order: Order?

    public init(user: String? = nil, orders: [Order]? = nil, order: Order? = nil) {
        self.user = user
        self.orders = orders
        self.order = order
    }

    public init(from object: JSONObject) throws(JSONError) {
        user = try object.read("user")
        orders = try object.read("orders")
        order = try object.read("order")
    }

    public func write(to object: inout JSONObject) {
        object.write(user, as: "user")
        object.write(orders, as: "orders")
        object.write(order, as: "order")
    }
}
