/// Counts the requests of each client in the memory of this process.
///
/// A client may send `requests` at once, and after that one more each time `period / requests` has passed. One moment per
/// client is enough for that: the moment at which the client may again send all of them.
actor RequestCounts {
    private let interval: Duration
    private let burst: Duration
    private let capacity: Int
    private var fullAgain: [IPAddress?: ContinuousClock.Instant] = [:]

    var clientCount: Int { fullAgain.count }

    /// `capacity` is the number of clients that are remembered at once.
    init(requests: Int, period: Duration, capacity: Int) {
        precondition(
            requests > 0 && period > .zero, "Zindari: a limit needs requests and a period above zero")
        precondition(capacity > 0, "Zindari: a limit must remember at least one client")
        interval = period / requests
        burst = interval * (requests - 1)
        self.capacity = capacity
    }

    /// Counts a request and returns `nil`, or returns how long the client has to wait. Refused requests do not count.
    ///
    /// `nil` as `client` stands for all clients whose address is unknown.
    func wait(for client: IPAddress?, at now: ContinuousClock.Instant) -> Duration? {
        let known = fullAgain[client]
        let start = max(known ?? now, now)
        let excess = now.duration(to: start) - burst
        guard excess <= .zero else { return excess }
        if known == nil, fullAgain.count >= capacity { makeRoom(at: now) }
        fullAgain[client] = start.advanced(by: interval)
        return nil
    }

    /// Forgetting a client that may send everything again changes nothing. If that is not enough, the clients that are
    /// nearest to it go, so those who are refused stay refused. A tenth at once keeps the work for each request small.
    private func makeRoom(at now: ContinuousClock.Instant) {
        fullAgain = fullAgain.filter { $0.value > now }
        let excess = fullAgain.count - (capacity - max(1, capacity / 10))
        guard excess > 0 else { return }
        for (client, _) in fullAgain.sorted(by: { $0.value < $1.value }).prefix(excess) {
            fullAgain.removeValue(forKey: client)
        }
    }
}
