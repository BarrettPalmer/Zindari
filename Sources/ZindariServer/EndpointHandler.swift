import ZindariModels
import ZindariRouter

/// One request to an endpoint, with its content already read.
public struct EndpointCall<Values: Sendable, Input: Model> {
    public let request: Request
    /// The values in the address.
    public let values: Values
    public let input: Input
}

extension Handler {
    /// Answers an endpoint. Content that is not valid JSON for `Input` is refused before `respond` runs, and so is content
    /// larger than `limit` bytes. `respond` must still check what the values mean, and who sent them.
    public init<Values: Sendable, Input: Model & SendableMetatype, Output: Model & SendableMetatype>(
        _ endpoint: Endpoint<Values, Input, Output>, limit: Int = 1_000_000,
        respond: @escaping @Sendable (EndpointCall<Values, Input>) async throws -> Output
    ) {
        self.init(endpoint.method, endpoint.route) { request, values in
            let json = endpoint.hasInput ? try await Self.readJSON(from: request, limit: limit) : .null
            let call = EndpointCall(
                request: request, values: values, input: try Self.decode(Input.self, from: json))
            return Response(json: try await respond(call))
        }
    }

    private static func readJSON(from request: Request, limit: Int) async throws -> JSONValue {
        // A form on another website cannot send this type without asking the server first.
        let type = request.headers["content-type"]?.lowercased().prefix { $0 != ";" && $0 != " " }
        guard type == "application/json" else {
            throw RequestError(.unsupportedMediaType, "The request must have the type application/json")
        }
        let bytes = try await request.body.collect(upTo: limit)
        do {
            return try JSONValue(parsing: bytes)
        } catch {
            throw RequestError(.badRequest, "The request is not valid JSON")
        }
    }

    private static func decode<Input: Model>(_ type: Input.Type, from json: JSONValue) throws -> Input {
        do {
            return try Input(json: json)
        } catch {
            switch error {
            case .missingField(let name): throw RequestError(.badRequest, "The field \(name) is missing")
            case .wrongType(""): throw RequestError(.badRequest, "The request has the wrong type")
            case .wrongType(let name): throw RequestError(.badRequest, "The field \(name) has the wrong type")
            case .invalidSyntax, .tooDeep: throw RequestError(.badRequest, "The request is not valid")
            }
        }
    }
}

extension Response {
    /// A model as JSON. Browsers and proxies do not store it, because it may be meant for one person.
    public init<Content: Model>(status: Status = .ok, json content: Content) {
        self.init(status: status, body: ResponseBody(content.json.bytes))
        headers["content-type"] = "application/json"
        headers["cache-control"] = "no-store"
        headers["x-content-type-options"] = "nosniff"
    }
}
