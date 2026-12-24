@_exported import ZindariModels

public enum Method: String, CaseIterable, Sendable {
    case get = "GET"
    case head = "HEAD"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
    case options = "OPTIONS"
}

/// One operation of a server, described once for both sides. The server registers a handler for it and the browser sends
/// requests to it, so a different type on either side does not compile.
///
/// ```swift
/// let createOrder = Endpoint(.post, Route("/api/orders"), request: NewOrder.self, response: Order.self)
/// ```
/// Everything in it is public. The server must still check every value, because anyone can send requests.
public struct Endpoint<Values: Sendable, Input: Model, Output: Model>: Sendable {
    public let method: Method
    public let route: Route<Values>
    /// False for endpoints whose requests carry no content.
    public let hasInput: Bool

    public init(_ method: Method, _ route: Route<Values>, request: Input.Type, response: Output.Type) {
        guard method != .get, method != .head else {
            fatalError(
                "Zindari: requests to \(route.pattern) cannot have content, because browsers send none with GET"
            )
        }
        self.method = method
        self.route = route
        hasInput = true
    }
}

extension Endpoint where Input == Nothing {
    public init(_ method: Method, _ route: Route<Values>, response: Output.Type) {
        self.method = method
        self.route = route
        hasInput = false
    }
}

/// Stands for no content, for example as the response of an endpoint that only deletes something.
public struct Nothing: Model, Equatable, Sendable {
    public init() {}

    public init(json: JSONValue) throws(JSONError) {}

    public var json: JSONValue { .null }
}
