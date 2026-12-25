import ZindariHummingbird
import ZindariServer

/// Usage: `OrdersServer <folder with the web build> <port>`
@main
struct Main {
    static func main() async throws {
        guard CommandLine.arguments.count == 3, let port = Int(CommandLine.arguments[2]) else {
            return print("Usage: OrdersServer <folder with the web build> <port>")
        }
        let store = MemoryOrderStore()
        let application = ServerApplication(
            pageHandlers(for: store) + endpointHandlers(for: store),
            files: try SiteFiles(contentsOf: CommandLine.arguments[1]),
            // Without HTTPS, because this example runs on one computer.
            middleware: [.sessions(in: MemorySessionStore(), isSecure: false)]
        ) { error, request in
            print("Request \(request.id) failed: \(error)")
        }
        try await application.serve(port: port)
    }
}
