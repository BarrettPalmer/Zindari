/// A code that was sent to somebody, as a `LoginCodeStore` receives it. `id` and `code` are secrets.
public struct LoginCode: Sendable {
    /// Known only to the browser that asked for the code.
    public let id: String
    public let address: EmailAddress
    public let code: String
    public let lifetime: Duration
    /// How many times somebody may try to enter the code.
    public let attempts: Int

    public init(id: String, address: EmailAddress, code: String, lifetime: Duration, attempts: Int) {
        self.id = id
        self.address = address
        self.code = code
        self.lifetime = lifetime
        self.attempts = attempts
    }
}

/// Remembers codes that were sent. Requests run at the same time, so each call must be one indivisible step.
public protocol LoginCodeStore: Sendable {
    /// Keeps the code and returns `true`. Returns `false` and keeps nothing if `limit` codes for its address were saved
    /// within the last `period`. Used and expired codes count too.
    func save(_ login: LoginCode, limit: Int, period: Duration) async throws -> Bool
    /// Uses up one attempt, whether the values are right or not, and returns whether all of them are. That succeeds once for
    /// each code, before its lifetime and its attempts end.
    func redeem(_ code: String, id: String, address: EmailAddress) async throws -> Bool
}

/// Keeps codes until the process ends. For tests, and for development with one server.
public actor MemoryLoginCodeStore: LoginCodeStore {
    private struct Entry {
        let login: LoginCode
        let begin: ContinuousClock.Instant
        var attempts: Int
    }

    private var entries: [String: Entry] = [:]

    public init() {}

    public func save(_ login: LoginCode, limit: Int, period: Duration) -> Bool {
        let now = ContinuousClock.now
        entries = entries.filter { $0.value.begin + period > now }
        guard entries.values.count(where: { $0.login.address == login.address }) < limit else { return false }
        entries[login.id] = Entry(login: login, begin: now, attempts: login.attempts)
        return true
    }

    public func redeem(_ code: String, id: String, address: EmailAddress) -> Bool {
        guard let entry = entries[id], entry.attempts > 0, entry.begin + entry.login.lifetime > .now else {
            return false
        }
        let isRight = Self.isEqual("\(address) \(code)", "\(entry.login.address) \(entry.login.code)")
        entries[id]?.attempts = isRight ? 0 : entry.attempts - 1
        return isRight
    }

    /// Takes equally long wherever the texts differ, so the time does not tell how much of a guess was right.
    private static func isEqual(_ first: String, _ second: String) -> Bool {
        guard first.utf8.count == second.utf8.count else { return false }
        return zip(first.utf8, second.utf8).reduce(UInt8(0)) { $0 | ($1.0 ^ $1.1) } == 0
    }
}
