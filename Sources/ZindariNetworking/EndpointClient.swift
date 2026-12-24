@_exported import ZindariRouter
@_exported import ZindariSignals

/// Sends requests to the application's own server. Pass it to the components that need it.
///
/// Platforms and tests provide `send`. It delivers one response, or `nil` if there is none, and returns a function that
/// cancels the request. After that, it delivers nothing.
public struct EndpointClient {
    public typealias Deliver = (IncomingResponse?) -> Void

    let send: (OutgoingRequest, @escaping Deliver) -> () -> Void

    public init(send: @escaping (OutgoingRequest, @escaping Deliver) -> () -> Void) {
        self.send = send
    }

    /// Prepares requests to one endpoint. Nothing is sent until `send` is called. Disposing the scope cancels a request
    /// that is still running.
    public func request<Values: Sendable, Input: Model, Output: Model>(
        _ endpoint: Endpoint<Values, Input, Output>, in scope: Scope
    ) -> EndpointRequest<Values, Input, Output> {
        EndpointRequest(endpoint, client: self, scope: scope)
    }
}

public struct OutgoingRequest: Equatable, Sendable {
    public let method: Method
    public let path: String
    /// JSON, or `nil` for a request without content.
    public let content: [UInt8]?
}

public struct IncomingResponse: Equatable, Sendable {
    public let status: Int
    public let content: [UInt8]

    public init(status: Int, content: [UInt8]) {
        self.status = status
        self.content = content
    }
}
