import ZindariRouter

public let listOrders = Endpoint(.get, Route("/api/orders"), response: [Order].self)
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
