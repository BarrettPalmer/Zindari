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
    private let middleware: [Middleware]
    private let origins: OriginCheck
    private let timeLimit: Duration
    private let onError: @Sendable (any Error, Request) -> Void

    /// The first handler that fits a request answers it, and then a file. `middleware` surrounds both.
    ///
    /// Requests from other websites that could change something are refused, except from `trustedOrigins`. A request that
    /// takes longer than `timeLimit` is cancelled; sending the response does not count. `onError` receives every error
    /// that is not a `RequestError`. The client only learns the request's identifier.
    public init(
        _ handlers: [Handler], files: SiteFiles = SiteFiles(), middleware: [Middleware] = [],
        trustedOrigins: Set<String> = [], timeLimit: Duration = .seconds(30),
        onError: @escaping @Sendable (any Error, Request) -> Void
    ) {
        self.handlers = handlers
        self.files = files
        self.middleware = middleware
        origins = OriginCheck(trusted: trustedOrigins)
        self.timeLimit = timeLimit
        self.onError = onError
    }

    public func respond(to request: Request) async -> Response {
        var response = await answerInTime(request)
        response.headers["x-request-id"] = request.id
        for (name, value) in Self.safeDefaults where response.headers[name] == nil {
            response.headers[name] = value
        }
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

    /// Browsers then neither guess types, nor show the answer inside another website, nor tell other websites addresses.
    /// A handler or middleware that sets one of these headers keeps its own value.
    private static let safeDefaults = [
        ("x-content-type-options", "nosniff"), ("x-frame-options", "DENY"),
        ("referrer-policy", "same-origin"),
        ("cross-origin-resource-policy", "same-origin"),
    ]

    private func answerInTime(_ request: Request) async -> Response {
        await withTaskGroup(of: Response?.self) { group in
            group.addTask { await pass(request, through: middleware[...]) }
            group.addTask {
                // Fails only when the answer was faster.
                try? await Task.sleep(for: timeLimit)
                return nil
            }
            let first = await group.next()
            group.cancelAll()
            if let first, let response = first { return response }
            var response = Response(status: .serviceUnavailable, text: "The request took too long")
            // The client may still be sending, as slowly as it likes.
            response.headers["connection"] = "close"
            return response
        }
    }

    private func pass(_ request: Request, through steps: ArraySlice<Middleware>) async -> Response {
        do {
            guard let step = steps.first else {
                try origins.check(request)
                return try await findHandler(for: request)(request)
            }
            return try await step.respond(request) { await pass($0, through: steps.dropFirst()) }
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
        if candidates.isEmpty, let file = request.address.flatMap(files.file) {
            candidates = [(method: .get, respond: { file.response(to: $0.headers) })]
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
