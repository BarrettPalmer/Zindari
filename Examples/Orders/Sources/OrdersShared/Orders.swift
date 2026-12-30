import ZindariRouter

public let homePage = Route("/")
public let orderPage = Route("/orders/{id}", Int64.self)

public let listOrders = Endpoint(.get, Route("/api/orders"), response: [Order].self)
public let findOrder = Endpoint(.get, Route("/api/orders/{id}", Int64.self), response: Order.self)
public let createOrder = Endpoint(.post, Route("/api/orders"), request: NewOrder.self, response: Order.self)
public let deleteOrder = Endpoint(.delete, Route("/api/orders/{id}", Int64.self), response: Nothing.self)

/// Sends a code to an address. The answer is the same for every address, known or not.
public let requestCode = Endpoint(
    .post, Route("/api/login-codes"), request: CodeRequest.self, response: PendingLogin.self)
public let logIn = Endpoint(.post, Route("/api/session"), request: Login.self, response: Nothing.self)
public let logOut = Endpoint(.delete, Route("/api/session"), response: Nothing.self)

public struct CodeRequest: ModelObject {
    public let address: String

    public init(address: String) {
        self.address = address
    }

    public init(from object: JSONObject) throws(JSONError) {
        address = try object.read("address")
    }

    public func write(to object: inout JSONObject) {
        object.write(address, as: "address")
    }
}

/// A login that waits for the code. Only the browser that asked knows the `id`, and the code is useless without it.
public struct PendingLogin: ModelObject, Equatable, Sendable {
    public let id: String
    /// As the server writes it, which is also how it names the user.
    public let address: String

    public init(id: String, address: String) {
        self.id = id
        self.address = address
    }

    public init(from object: JSONObject) throws(JSONError) {
        id = try object.read("id")
        address = try object.read("address")
    }

    public func write(to object: inout JSONObject) {
        object.write(id, as: "id")
        object.write(address, as: "address")
    }
}

public struct Login: ModelObject {
    public let pending: PendingLogin
    public let code: String

    public init(_ pending: PendingLogin, code: String) {
        self.pending = pending
        self.code = code
    }

    public init(from object: JSONObject) throws(JSONError) {
        pending = try object.read("pending")
        code = try object.read("code")
    }

    public func write(to object: inout JSONObject) {
        object.write(pending, as: "pending")
        object.write(code, as: "code")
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
