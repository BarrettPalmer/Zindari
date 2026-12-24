public enum Status: Int, Sendable {
    case ok = 200
    case created = 201
    case noContent = 204
    case seeOther = 303
    case notModified = 304
    case badRequest = 400
    case unauthorized = 401
    case forbidden = 403
    case notFound = 404
    case methodNotAllowed = 405
    case conflict = 409
    case contentTooLarge = 413
    case unsupportedMediaType = 415
    case unprocessableContent = 422
    case tooManyRequests = 429
    case internalServerError = 500
    case serviceUnavailable = 503

    var hasContent: Bool { self != .noContent && self != .notModified }
}

public struct Response: Sendable {
    public var status: Status
    public var headers: Headers
    public var body: ResponseBody

    public init(status: Status = .ok, headers: Headers = Headers(), body: ResponseBody = ResponseBody([])) {
        self.status = status
        self.headers = headers
        self.body = body
    }

    /// Plain text. Browsers show it literally and never as markup.
    public init(status: Status = .ok, text: String) {
        self.init(status: status, body: ResponseBody(Array(text.utf8)))
        headers["content-type"] = "text/plain; charset=utf-8"
        headers["x-content-type-options"] = "nosniff"
    }
}

/// The content of a response, either complete or produced while it is sent.
public struct ResponseBody: Sendable {
    /// Not `Sendable`, so parts cannot be sent concurrently and arrive in a random order.
    public typealias Send = ([UInt8]) async throws -> Void

    /// `nil` if the length is only known at the end.
    public let length: Int?
    private let produce: @Sendable (Send) async throws -> Void

    private init(length: Int?, produce: @escaping @Sendable (Send) async throws -> Void) {
        self.length = length
        self.produce = produce
    }

    public init(_ bytes: [UInt8]) {
        self.init(length: bytes.count) { send in
            if !bytes.isEmpty { try await send(bytes) }
        }
    }

    /// Sends each part as soon as `produce` passes it on. If `produce` fails, the client sees an incomplete response.
    public init(streaming produce: @escaping @Sendable (Send) async throws -> Void) {
        self.init(length: nil, produce: produce)
    }

    /// For adapters: passes each part to `send`.
    public func write(to send: Send) async throws {
        try await produce(send)
    }

    /// Describes the same content without sending it, as the answer to a HEAD request does.
    func withoutContent() -> ResponseBody {
        ResponseBody(length: length) { _ in }
    }

    func reportingErrors(to report: @escaping @Sendable (any Error) -> Void) -> ResponseBody {
        ResponseBody(length: length) { send in
            do {
                try await produce(send)
            } catch {
                report(error)
                throw error
            }
        }
    }
}
