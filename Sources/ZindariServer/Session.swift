/// Remembers who is logged in. Identifiers are secrets: whoever has one is logged in.
public protocol SessionStore: Sendable {
    /// The user of a session, or `nil` if the session does not exist or its lifetime is over.
    func user(ofSession id: String) async throws -> String?
    func save(session id: String, user: String, lifetime: Duration) async throws
    func remove(session id: String) async throws
    /// Ends every session of a user, except the one with the identifier `id`. `nil` keeps none. An unknown user is not an
    /// error.
    ///
    /// When the call returns, `user(ofSession:)` finds none of the other sessions whose `save` had returned before the call
    /// began. A session that is saved while the call runs may remain.
    func removeSessions(ofUser user: String, except id: String?) async throws
}

/// Keeps sessions until the process ends. For tests, and for development with one server.
public actor MemorySessionStore: SessionStore {
    private var sessions: [String: (user: String, end: ContinuousClock.Instant)] = [:]

    public init() {}

    public func user(ofSession id: String) -> String? {
        guard let session = sessions[id], session.end > .now else { return nil }
        return session.user
    }

    public func save(session id: String, user: String, lifetime: Duration) {
        sessions = sessions.filter { $0.value.end > .now }
        sessions[id] = (user, .now + lifetime)
    }

    public func remove(session id: String) {
        sessions[id] = nil
    }

    public func removeSessions(ofUser user: String, except id: String?) {
        sessions = sessions.filter { $0.value.user != user || $0.key == id }
    }
}

/// Who sent a request. The store is asked only when a handler wants to know.
public actor Session {
    enum Change {
        case begun(id: String)
        case ended
    }

    /// What the browser has to be told.
    private(set) var change: Change?
    private let store: any SessionStore
    private let lifetime: Duration
    private var id: String?
    private var knownUser: String?
    private var isLoaded = false

    init(id: String?, store: any SessionStore, lifetime: Duration) {
        self.id = id
        self.store = store
        self.lifetime = lifetime
    }

    /// The user that `logIn(as:)` named, or `nil` if nobody is logged in.
    public func user() async throws -> String? {
        if !isLoaded, let id {
            let user = try await store.user(ofSession: id)
            // Somebody may have logged in or out while the store was working.
            if !isLoaded { (knownUser, isLoaded) = (user, true) }
        }
        return knownUser
    }

    /// The user, or status 401 if nobody is logged in. Handlers still check what this user may do.
    public func requireUser() async throws -> String {
        guard let user = try await user() else { throw RequestError(.unauthorized, "Please log in.") }
        return user
    }

    /// Starts a new session. Call it only after checking who the user is, for example with a password.
    ///
    /// The identifier is always a new one. Otherwise somebody who knew the old one would be logged in too.
    public func logIn(as user: String) async throws {
        try await logOut()
        let id = Self.makeID()
        try await store.save(session: id, user: user, lifetime: lifetime)
        (self.id, knownUser, change) = (id, user, .begun(id: id))
    }

    public func logOut() async throws {
        if let id { try await store.remove(session: id) }
        (id, knownUser, isLoaded, change) = (nil, nil, true, .ended)
    }

    /// Ends every session of this user, this one included, for example after a phone was lost. Throws status 401, and
    /// ends nothing, if this session is no longer valid.
    ///
    /// Requests that already know their user finish as that user. A login at the same moment may remain. To end the
    /// sessions of somebody else, call `removeSessions(ofUser:except:)` of the store.
    public func logOutEverywhere() async throws {
        let session = try await requireStoredSession()
        try await store.removeSessions(ofUser: session.user, except: nil)
        try await logOut()
    }

    /// Like `logOutEverywhere()`, but this session remains.
    public func logOutElsewhere() async throws {
        let session = try await requireStoredSession()
        try await store.removeSessions(ofUser: session.user, except: session.id)
    }

    /// Asks the store again: a session that was ended while its request was running must not end others.
    private func requireStoredSession() async throws -> (id: String, user: String) {
        if let id, let user = try await store.user(ofSession: id) { return (id, user) }
        throw RequestError(.unauthorized, "Please log in.")
    }

    /// 256 bits from the system's generator for cryptographic purposes.
    static func makeID() -> String {
        var generator = SystemRandomNumberGenerator()
        return (0..<32).map { _ in
            let byte = UInt8.random(in: .min ... .max, using: &generator)
            return (byte < 16 ? "0" : "") + String(byte, radix: 16)
        }.joined()
    }

    static func isID(_ text: String) -> Bool {
        text.utf8.count == 64
            && text.utf8.allSatisfy {
                (UInt8(ascii: "0")...UInt8(ascii: "9")).contains($0)
                    || (UInt8(ascii: "a")...UInt8(ascii: "f")).contains($0)
            }
    }
}
