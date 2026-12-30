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

extension Endpoint {
    /// The same operation, which may also refuse a request with a value of this type.
    ///
    /// ```swift
    /// let createOrder = Endpoint(.post, Route("/api/orders"), request: NewOrder.self, response: Order.self)
    ///     .failing(with: OrderProblem.self)
    /// ```
    public func failing<Failure: Model>(
        with failure: Failure.Type
    ) -> FailableEndpoint<Values, Input, Output, Failure> {
        FailableEndpoint(endpoint: self)
    }
}

/// An endpoint that declares the errors that its server may answer with. Create it with `Endpoint.failing(with:)`.
public struct FailableEndpoint<Values: Sendable, Input: Model, Output: Model, Failure: Model>: Sendable {
    public let endpoint: Endpoint<Values, Input, Output>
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
