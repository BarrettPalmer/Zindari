import HTTPTypes
import Hummingbird
import NIOCore
public import ZindariServer

extension ServerApplication {
    /// Serves this application with Hummingbird over HTTP/1.1 until the process receives SIGTERM or SIGINT. Requests that are
    /// in progress then finish first.
    ///
    /// The default host accepts connections from this computer only. Use `0.0.0.0` in a container. This server does not
    /// encrypt; run it behind a proxy that provides HTTPS.
    public func serve(host: String = "127.0.0.1", port: Int) async throws {
        try await makeHummingbirdApplication(host: host, port: port).runService()
    }

    /// A connection that stays silent for `idleTimeout` is closed, so that silent clients cannot use up all connections.
    func makeHummingbirdApplication(
        host: String, port: Int, idleTimeout: TimeAmount = .seconds(60)
    ) -> Hummingbird.Application<HummingbirdResponder> {
        Hummingbird.Application(
            responder: HummingbirdResponder(application: self),
            server: .http1(configuration: .init(idleTimeout: idleTimeout)),
            configuration: .init(address: .hostname(host, port: port), serverName: nil))
    }
}

/// Hummingbird's usual context does not tell who is connected.
struct ConnectionContext: RequestContext {
    var coreContext: CoreRequestContextStorage
    let peerAddress: String?

    init(source: ApplicationRequestContextSource) {
        coreContext = .init(source: source)
        peerAddress = source.channel.remoteAddress?.ipAddress
    }
}

struct HummingbirdResponder: HTTPResponder {
    typealias Context = ConnectionContext

    let application: ServerApplication

    func respond(to request: Hummingbird.Request, context: Context) async throws -> Hummingbird.Response {
        guard let method = ZindariServer.Method(rawValue: request.method.rawValue) else {
            return Hummingbird.Response(status: .notImplemented)
        }
        let response = await application.respond(
            to: ZindariServer.Request(
                method, request.head.path ?? "", headers: headers(of: request),
                body: ZindariServer.RequestBody(request.body.map { Array($0.readableBytesView) }),
                peerAddress: context.peerAddress))
        return convert(response)
    }

    private func headers(of request: Hummingbird.Request) -> Headers {
        var headers = Headers()
        // Hummingbird keeps this one apart from the others.
        if let host = request.head.authority { headers.add(host, for: "host") }
        for field in request.headers { headers.add(field.value, for: field.name.rawName) }
        return headers
    }

    private func convert(_ response: ZindariServer.Response) -> Hummingbird.Response {
        var fields = HTTPFields()
        for field in response.headers.fields {
            guard let name = HTTPField.Name(field.name) else { continue }
            fields.append(HTTPField(name: name, value: field.value))
        }
        let body = Hummingbird.ResponseBody { writer in
            try await response.body.write { try await writer.write(ByteBuffer(bytes: $0)) }
            try await writer.finish(nil)
            // Hummingbird would wait for the rest of the request. An error makes it close the connection.
            if response.headers["connection"] == "close" { throw CancellationError() }
        }
        return Hummingbird.Response(
            status: .init(code: response.status.rawValue), headers: fields, body: body)
    }
}
