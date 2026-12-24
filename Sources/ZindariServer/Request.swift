import ZindariRouter

public enum Method: String, CaseIterable, Sendable {
    case get = "GET"
    case head = "HEAD"
    case post = "POST"
    case put = "PUT"
    case patch = "PATCH"
    case delete = "DELETE"
    case options = "OPTIONS"
}

/// One request, independent of the server that received it. Everything in it is untrusted, except `id`.
public struct Request: Sendable {
    /// Chosen by Zindari. The response carries it as `x-request-id`, which connects a report from a user with the log.
    public let id: String
    public let method: Method
    /// The path and query exactly as received.
    public let target: String
    /// `nil` if the path is unclear, for example because it contains `..`.
    public let address: Address?
    public var headers: Headers
    public let body: RequestBody

    public init(
        _ method: Method, _ target: String, headers: Headers = Headers(), body: RequestBody = RequestBody([])
    ) {
        let digits = String(UInt64.random(in: .min ... .max), radix: 16)
        id = String(repeating: "0", count: 16 - digits.count) + digits
        self.method = method
        self.target = target
        address = Address(parsing: target)
        self.headers = headers
        self.body = body
    }
}

/// Stops a request with a status and a message that the client may see.
public struct RequestError: Error, Equatable {
    public let status: Status
    public let message: String

    public init(_ status: Status, _ message: String) {
        self.status = status
        self.message = message
    }
}
