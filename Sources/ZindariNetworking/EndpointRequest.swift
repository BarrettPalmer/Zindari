import ZindariRouter
import ZindariSignals

/// Requests to one endpoint, and the state of the latest one as a reactive value.
///
/// Sending a GET request again cancels the one before, so an old response never replaces a newer one. Other requests can
/// change something on the server. While one of them is running, `send` does nothing, so pressing a button twice does not
/// create two orders.
public final class EndpointRequest<Values: Sendable, Input: Model, Output: Model> {
    private let endpoint: Endpoint<Values, Input, Output>
    private let client: EndpointClient
    private let current: Signal<RequestState<Output>>
    private var isActive = true
    private var lastAttempt = 0
    private var runningAttempt: Int?
    private var cancelRunning: () -> Void = {}

    init(_ endpoint: Endpoint<Values, Input, Output>, client: EndpointClient, scope: Scope, initial: Output?)
    {
        self.endpoint = endpoint
        self.client = client
        current = scope.signal(initial.map { .loaded($0) } ?? .idle, isEqual: { _, _ in false })
        scope.onCleanup { [self] in
            isActive = false
            cancel()
        }
    }

    /// Reading it subscribes, like reading a signal.
    public var state: RequestState<Output> { current.value }

    public func send(_ values: Values, _ input: Input) {
        guard isActive else { return }
        if runningAttempt != nil {
            guard endpoint.method == .get || endpoint.method == .head else { return }
            cancel()
        }
        lastAttempt += 1
        let attempt = lastAttempt
        runningAttempt = attempt
        current.value = .loading(previous: current.peek().value)
        let request = OutgoingRequest(
            method: endpoint.method, path: endpoint.route.path(for: values),
            content: endpoint.hasInput ? input.json.bytes : nil)
        cancelRunning = client.send(request) { [self] in finish(attempt, with: $0) }
    }

    private func cancel() {
        guard runningAttempt != nil else { return }
        runningAttempt = nil
        cancelRunning()
        cancelRunning = {}
    }

    private func finish(_ attempt: Int, with response: IncomingResponse?) {
        guard runningAttempt == attempt else { return }
        runningAttempt = nil
        current.value = read(response)
    }

    private func read(_ response: IncomingResponse?) -> RequestState<Output> {
        guard let response else { return .failed(.unreachable) }
        guard (200..<300).contains(response.status) else {
            // A declared error is data for the application, not a message for the user.
            let message = response.isDeclaredFailure ? "" : String(decoding: response.content, as: UTF8.self)
            return .failed(.refused(status: response.status, message: message))
        }
        do {
            return .loaded(try Output(json: JSONValue(parsing: response.content)))
        } catch {
            return .failed(.unreadable)
        }
    }
}

extension EndpointRequest where Values == Void, Input == Nothing {
    public func send() { send((), Nothing()) }
}

extension EndpointRequest where Input == Nothing {
    public func send(_ values: Values) { send(values, Nothing()) }
}

extension EndpointRequest where Values == Void {
    public func send(_ input: Input) { send((), input) }
}

public enum RequestState<Output> {
    case idle
    /// `previous` is the last content that was loaded, so that a page can keep showing it.
    case loading(previous: Output?)
    case loaded(Output)
    case failed(RequestFailure)

    /// The loaded content, or the previous one while new content is loading.
    public var value: Output? {
        switch self {
        case .loaded(let value): value
        case .loading(let previous): previous
        case .idle, .failed: nil
        }
    }

    public var isLoading: Bool {
        if case .loading = self { true } else { false }
    }

    public var failure: RequestFailure? {
        if case .failed(let failure) = self { failure } else { nil }
    }
}

public enum RequestFailure: Error, Equatable, Sendable {
    /// There was no response. The server may still have received the request.
    case unreachable
    /// The server refused the request. `message` is meant for the user, and is empty if the server gave none.
    case refused(status: Int, message: String)
    /// The response does not have the form that the endpoint describes.
    case unreadable
}
