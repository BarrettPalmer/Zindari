/// Delivers email. An adapter implements it for one provider.
public protocol EmailSender: Sendable {
    /// Returns when the provider has accepted the message, and throws if it did not. Errors must not contain the message,
    /// because applications log them.
    func send(_ message: EmailMessage) async throws
}

/// One message to one person. Neither the recipient nor the subject can add a header.
public struct EmailMessage: Equatable, Sendable {
    public let recipient: EmailAddress
    public let subject: String
    public let text: String
    /// Markup, sent as it is. Whoever writes the message must escape values from outside.
    public let html: String

    /// Line breaks and other control characters in `subject` become spaces.
    public init(to recipient: EmailAddress, subject: String, text: String, html: String) {
        self.recipient = recipient
        self.text = text
        self.html = html
        var line = ""
        for scalar in subject.unicodeScalars {
            switch scalar.properties.generalCategory {
            case .control, .lineSeparator, .paragraphSeparator: line.append(" ")
            default: line.unicodeScalars.append(scalar)
            }
        }
        self.subject = line
    }
}

/// Delivers nothing and remembers every message until the process ends. For tests.
public actor RecordingEmailSender: EmailSender {
    public private(set) var messages: [EmailMessage] = []

    public init() {}

    public func send(_ message: EmailMessage) {
        messages.append(message)
    }
}
