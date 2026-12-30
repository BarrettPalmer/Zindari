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

    /// For rendering on a server: it sends nothing, so requests stay `loading`, as they are when the page starts in the
    /// browser. Handlers load the data of a page before they render it.
    public static var inactive: EndpointClient {
        EndpointClient { _, _ in {} }
    }

    /// Prepares requests to one endpoint. Nothing is sent until `send` is called. Disposing the scope cancels a request
    /// that is still running. If there is an `initial` output, such as data that came with the page, the state starts with it.
    public func request<Values: Sendable, Input: Model, Output: Model>(
        _ endpoint: Endpoint<Values, Input, Output>, in scope: Scope, initial: Output? = nil
    ) -> EndpointRequest<Values, Input, Output> {
        EndpointRequest(endpoint, client: self, scope: scope, initial: initial)
    }
}

extension EndpointClient {
    /// The same for an endpoint that declares its errors. The request also gives them as values.
    public func request<Values: Sendable, Input: Model, Output: Model, Failure: Model>(
        _ endpoint: FailableEndpoint<Values, Input, Output, Failure>, in scope: Scope, initial: Output? = nil
    ) -> FailableRequest<Values, Input, Output, Failure> {
        FailableRequest(endpoint.endpoint, client: self, scope: scope, initial: initial)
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
    /// True only if the application's server marked the content as an error that its endpoint declares.
    public let isDeclaredFailure: Bool

    public init(status: Int, content: [UInt8], isDeclaredFailure: Bool = false) {
        self.status = status
        self.content = content
        self.isDeclaredFailure = isDeclaredFailure
    }
}
