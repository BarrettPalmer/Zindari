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
            let call = try await Self.read(endpoint, request: request, values: values, limit: limit)
            return Response(json: try await respond(call))
        }
    }

    /// Answers an endpoint that declares its errors. `respond` refuses with a value of the declared type, which gets
    /// status 422, or with an `EndpointError` that holds one. Every other error is treated as for any endpoint.
    public init<
        Values: Sendable, Input: Model & SendableMetatype, Output: Model & SendableMetatype,
        Failure: Model & Sendable
    >(
        _ endpoint: FailableEndpoint<Values, Input, Output, Failure>, limit: Int = 1_000_000,
        respond: @escaping @Sendable (EndpointCall<Values, Input>) async throws -> Output
    ) {
        let plain = endpoint.endpoint
        self.init(plain.method, plain.route) { request, values in
            let call = try await Self.read(plain, request: request, values: values, limit: limit)
            do {
                return Response(json: try await respond(call))
            } catch let error as EndpointError<Failure> {
                return Response(status: error.status, failure: error.content)
            } catch {
                guard let content = error as? Failure else { throw error }
                return Response(status: .unprocessableContent, failure: content)
            }
        }
    }

    private static func read<Values: Sendable, Input: Model, Output: Model>(
        _ endpoint: Endpoint<Values, Input, Output>, request: Request, values: Values, limit: Int
    ) async throws -> EndpointCall<Values, Input> {
        let json = endpoint.hasInput ? try await readJSON(from: request, limit: limit) : .null
        return EndpointCall(request: request, values: values, input: try decode(Input.self, from: json))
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

/// A declared error with a status of its own. Throw it from the handler of a `FailableEndpoint` with the same type.
public struct EndpointError<Content: Model & Sendable>: Error {
    public let content: Content
    public let status: Status

    public init(_ content: Content, status: Status = .unprocessableContent) {
        guard status.rawValue >= 400 else {
            fatalError("Zindari: the status of an error must be 400 or higher")
        }
        self.content = content
        self.status = status
    }
}

extension Response {
    /// The browser runtime passes on an error's content only with this type, which no proxy or login page sends.
    fileprivate init<Content: Model>(status: Status, failure content: Content) {
        self.init(status: status, json: content)
        headers["content-type"] = "application/vnd.zindari.failure+json"
    }

    /// A model as JSON. Browsers and proxies do not store it, because it may be meant for one person.
    public init<Content: Model>(status: Status = .ok, json content: Content) {
        self.init(status: status, body: ResponseBody(content.json.bytes))
        headers["content-type"] = "application/json"
        headers["cache-control"] = "no-store"
        headers["x-content-type-options"] = "nosniff"
    }
}
