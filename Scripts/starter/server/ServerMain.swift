import Foundation
import ZindariHummingbird
import ZindariServer

@main
struct Main {
    /// Reads `PORT`, `HOST` and `WEB_FILES`, the folder with the web build.
    static func main() async throws {
        let environment = ProcessInfo.processInfo.environment
        guard let port = UInt16(environment["PORT"] ?? "8080"), port > 0 else {
            throw SettingsError(description: "PORT must be a number between 1 and 65535")
        }
        let files = environment["WEB_FILES"] ?? "dist/StarterClient-embedded"
        let application = ServerApplication(handlers, files: try SiteFiles(contentsOf: files)) {
            error, request in
            print("Request \(request.id) failed: \(String(reflecting: error))")
        }
        try await application.serve(host: environment["HOST"] ?? "127.0.0.1", port: Int(port))
    }
}

struct SettingsError: Error, CustomStringConvertible {
    let description: String
}
