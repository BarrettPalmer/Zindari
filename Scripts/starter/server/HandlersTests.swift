import Testing
import ZindariServer

@testable import StarterServer

private func text(at target: String) async throws -> String {
    let application = ServerApplication(handlers) { error, _ in Issue.record(error) }
    let response = await application.respond(to: Request(.get, target))
    #expect(response.status == .ok)
    var bytes: [UInt8] = []
    try await response.body.write { bytes += $0 }
    return String(decoding: bytes, as: UTF8.self)
}

@Test func thePageArrivesWithItsContent() async throws {
    #expect(try await text(at: "/").contains("Hello, rendered on the server"))
}

@Test func theEndpointAnswers() async throws {
    #expect(try await text(at: "/api/greeting") == #"{"message":"Hello from the endpoint"}"#)
}
