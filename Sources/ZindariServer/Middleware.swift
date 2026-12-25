/// A step around every request, for example to log it or to find out who sent it.
///
/// The first step in the list of a `ServerApplication` sees a request first and its response last.
public struct Middleware: Sendable {
    /// Passes the request on. It always gives a response: errors of later steps and handlers have become one already.
    public typealias Next = @Sendable (Request) async -> Response

    let respond: @Sendable (Request, Next) async throws -> Response

    public init(_ respond: @escaping @Sendable (Request, Next) async throws -> Response) {
        self.respond = respond
    }
}
