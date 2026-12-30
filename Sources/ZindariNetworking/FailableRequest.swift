import ZindariRouter
import ZindariSignals

/// Requests to an endpoint that declares its errors. It sends and behaves like an `EndpointRequest`, and also gives a
/// declared error as a value. The state is then `refused` with that status and an empty message.
///
/// It holds an `EndpointRequest` instead of extending it, so that applications without declared errors do not grow.
public final class FailableRequest<Values: Sendable, Input: Model, Output: Model, Failure: Model> {
    private let request: EndpointRequest<Values, Input, Output>
    private let latest: LatestFailure<Failure>

    init(_ endpoint: Endpoint<Values, Input, Output>, client: EndpointClient, scope: Scope, initial: Output?)
    {
        let latest = LatestFailure<Failure>()
        self.latest = latest
        request = EndpointRequest(endpoint, client: latest.reading(client), scope: scope, initial: initial)
    }

    /// Reading it subscribes, like reading a signal.
    public var state: RequestState<Output> {
        let state = request.state
        guard case .failed = state, latest.isUnreadable else { return state }
        return .failed(.unreadable)
    }

    /// The declared error of the latest request, or `nil` if it did not fail with one. Reading it subscribes, like reading
    /// `state`.
    public var declaredFailure: Failure? {
        guard case .failed = request.state else { return nil }
        return latest.value
    }

    public func send(_ values: Values, _ input: Input) {
        request.send(values, input)
    }
}

extension FailableRequest where Values == Void, Input == Nothing {
    public func send() { send((), Nothing()) }
}

extension FailableRequest where Input == Nothing {
    public func send(_ values: Values) { send(values, Nothing()) }
}

extension FailableRequest where Values == Void {
    public func send(_ input: Input) { send((), input) }
}

/// Reads the declared error from each response, before the request changes its state.
private final class LatestFailure<Failure: Model> {
    private(set) var value: Failure?
    private(set) var isUnreadable = false
    private var attempt = 0

    func reading(_ client: EndpointClient) -> EndpointClient {
        EndpointClient { [self] request, deliver in
            attempt += 1
            let sent = attempt
            return client.send(request) { [self] response in
                // An old error never replaces a newer one.
                if sent == attempt { read(response) }
                deliver(response)
            }
        }
    }

    private func read(_ response: IncomingResponse?) {
        value = nil
        isUnreadable = false
        guard let response, response.isDeclaredFailure, !(200..<300).contains(response.status) else { return }
        do {
            value = try Failure(json: JSONValue(parsing: response.content))
        } catch {
            isUnreadable = true
        }
    }
}
