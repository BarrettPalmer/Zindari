@_exported import ZindariRouter

/// Answers requests of one method on one route.
public struct Handler: Sendable {
    typealias Respond = @Sendable (Request) async throws -> Response

    let method: Method
    /// Returns `nil` if the address belongs to another route.
    let match: @Sendable (Address) -> Respond?

    public init<Values: Sendable>(
        _ method: Method, _ route: Route<Values>,
        respond: @escaping @Sendable (Request, Values) async throws -> Response
    ) {
        self.method = method
        match = { address in
            guard let values = route.values(in: address) else { return nil }
            return { request in try await respond(request, values) }
        }
    }

    public init(
        _ method: Method, _ route: Route<Void>,
        respond: @escaping @Sendable (Request) async throws -> Response
    ) {
        self.init(method, route) { request, _ in try await respond(request) }
    }
}

/// The server part of an application. It never depends on the server that runs it: tests call `respond(to:)` directly, and
/// an adapter such as ZindariHummingbird calls it for requests from the network.
public struct ServerApplication: Sendable {
    private let handlers: [Handler]
    private let files: SiteFiles
    private let onError: @Sendable (any Error, Request) -> Void

    /// The first handler that fits a request answers it, and then a file. `onError` receives every error that is not a `RequestError`.
    /// The client only learns the request's identifier.
    public init(
        _ handlers: [Handler], files: SiteFiles = SiteFiles(),
        onError: @escaping @Sendable (any Error, Request) -> Void
    ) {
        self.handlers = handlers
        self.files = files
        self.onError = onError
    }

    public func respond(to request: Request) async -> Response {
        var response = await answer(request)
        response.headers["x-request-id"] = request.id
        // Only the content decides about these. A wrong length would let one response run into the next.
        response.headers["transfer-encoding"] = nil
        response.headers["content-length"] =
            response.status.hasContent ? response.body.length.map { "\($0)" } : nil
        if request.method == .head || !response.status.hasContent {
            response.body = response.body.withoutContent()
        }
        response.body = response.body.reportingErrors { [onError] in onError($0, request) }
        return response
    }

    private func answer(_ request: Request) async -> Response {
        do {
            return try await findHandler(for: request)(request)
        } catch let error as RequestError {
            return Response(status: error.status, text: error.message)
        } catch let error as MethodNotAllowed {
            var response = Response(
                status: .methodNotAllowed, text: "This address does not support the method")
            response.headers["allow"] = error.allowed.map(\.rawValue).joined(separator: ", ")
            return response
        } catch {
            onError(error, request)
            return Response(status: .internalServerError, text: "Something went wrong. Request \(request.id)")
        }
    }

    private func findHandler(for request: Request) throws -> Handler.Respond {
        let candidates = request.address.map { address in
            handlers.compactMap { handler in
                handler.match(address).map { (method: handler.method, respond: $0) }
            }
        }
        guard var candidates else { throw RequestError(.notFound, "Not found") }
        if candidates.isEmpty, let file = request.address.flatMap(files.response) {
            candidates = [(method: .get, respond: { _ in file })]
        }
        guard !candidates.isEmpty else { throw RequestError(.notFound, "Not found") }
        if let exact = candidates.first(where: { $0.method == request.method }) { return exact.respond }
        if request.method == .head, let get = candidates.first(where: { $0.method == .get }) {
            return get.respond
        }
        let supported = Set(candidates.map(\.method))
        throw MethodNotAllowed(
            allowed: Method.allCases.filter {
                supported.contains($0) || $0 == .head && supported.contains(.get)
            })
    }
}

private struct MethodNotAllowed: Error {
    let allowed: [Method]
}
