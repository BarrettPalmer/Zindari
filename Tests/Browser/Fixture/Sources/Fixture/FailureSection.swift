import ZindariWeb

private struct Problem: ModelObject {
    let field: String
    let reason: String

    init(from object: JSONObject) throws(JSONError) {
        field = try object.read("field")
        reason = try object.read("reason")
    }

    func write(to object: inout JSONObject) {
        object.write(field, as: "field")
        object.write(reason, as: "reason")
    }
}

private let save = Endpoint(.post, Route("/api/fixture/notes"), request: String.self, response: String.self)
    .failing(with: Problem.self)

/// Sends a request whose answers the browser tests choose.
struct FailureSection: Component {
    func body(in scope: Scope) -> Element {
        let request = EndpointClient.browser.request(save, in: scope)
        Button("Save note") { request.send("note") }
        Text { "Save: \(describe(request))" }
    }

    private func describe(_ request: FailableRequest<Void, String, String, Problem>) -> String {
        switch request.state {
        case .idle: return "idle"
        case .loading: return "loading"
        case .loaded(let value): return "saved \(value)"
        case .failed(.unreachable): return "unreachable"
        case .failed(.unreadable): return "unreadable"
        case .failed(.refused(let status, let message)):
            guard let problem = request.declaredFailure else { return "refused \(status) [\(message)]" }
            return "problem \(status) \(problem.field): \(problem.reason)"
        }
    }
}
