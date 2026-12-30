/// Finds out whether somebody can read the email of an address, by sending a code there.
///
/// It never asks whether an address belongs to a user, so its answers cannot reveal that. Decide it after `confirm`, when
/// the person has proven that the address is theirs.
///
/// A code works only together with the identifier that `send(to:)` returned to the browser. So nobody else can use a code
/// they saw, or use up its attempts.
public struct LoginCodes: Sendable {
    /// Writes the message with the code. The subject is a bad place for it, because locked screens show subjects.
    public typealias Compose = @Sendable (_ recipient: EmailAddress, _ code: String) -> EmailMessage

    private static let digits = 8
    private let store: any LoginCodeStore
    private let sender: any EmailSender
    private let lifetime: Duration
    private let compose: Compose
    private let attempts = 5
    private let codesPerAddress = 5
    private let period = Duration.seconds(60 * 60)

    /// A code ends after `lifetime`, at most one hour, and after five attempts. Each address gets at most five codes an hour, so
    /// guessing for a whole year succeeds with a probability of about 0.2 %.
    public init(
        in store: any LoginCodeStore, sender: any EmailSender, lifetime: Duration = .seconds(10 * 60),
        compose: @escaping Compose
    ) {
        precondition(lifetime <= period, "Zindari: a login code may be valid for at most one hour")
        self.store = store
        self.sender = sender
        self.lifetime = lifetime
        self.compose = compose
    }

    /// Sends a new code. Give the result to the browser that asked, which returns it with the code. Codes that were sent
    /// before remain valid, so nobody can make them useless by asking for more.
    ///
    /// Throws a `RequestError` with status 429 if the address got too many codes.
    public func send(to address: EmailAddress) async throws -> String {
        let login = LoginCode(
            id: Session.makeID(), address: address, code: Self.makeCode(), lifetime: lifetime,
            attempts: attempts)
        guard try await store.save(login, limit: codesPerAddress, period: period) else {
            throw RequestError(
                .tooManyRequests, "Too many codes were requested for this address. Please try again later.")
        }
        try await sender.send(compose(address, login.code))
        return login.id
    }

    /// Returns if the code is right, once. Otherwise throws a `RequestError` with status 422, which does not tell what is
    /// wrong. Spaces in the code do not matter.
    public func confirm(_ code: String, id: String, address: EmailAddress) async throws {
        let code = code.filter { !$0.isWhitespace }
        // Other values cannot be right, and a database might refuse them with an error.
        let isPossible = code.utf8.count == Self.digits && code.utf8.allSatisfy { 48...57 ~= $0 }
        guard isPossible, Session.isID(id), try await store.redeem(code, id: id, address: address) else {
            throw RequestError(
                .unprocessableContent, "This code is wrong or no longer valid. You can request a new one.")
        }
    }

    private static func makeCode() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<digits).map { _ in String(Int.random(in: 0...9, using: &generator)) }.joined()
    }
}
