import Foundation
import ZindariServer

/// Writes messages to the server's log instead of delivering them. Whoever reads the log can log in as anybody, so
/// `Settings` allows it only on request.
struct LogEmailSender: EmailSender {
    func send(_ message: EmailMessage) async throws {
        // Unlike `print`, this does not wait for more output when the log is a file.
        try FileHandle.standardOutput.write(
            contentsOf: Data("Email to \(message.recipient): \(message.subject)\n\(message.text)\n".utf8))
    }
}
