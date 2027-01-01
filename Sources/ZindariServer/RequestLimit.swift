extension Middleware {
    /// Limits how many requests one client may send: `requests` at once, then one more each time `period / requests` has
    /// passed. Other requests get status 429 with `Retry-After`. Only requests for which `applies` returns `true` count,
    /// including those from other websites, which are refused only later.
    ///
    /// The client is the address of the connection, and for IPv6 its network of 64 bits. Requests without a known address
    /// all count as one client. Behind proxies, give their number as `proxies`: the address then comes from
    /// `X-Forwarded-For`, so the server must not be reachable except through them. Counts are kept in the memory of each
    /// server process.
    public static func limit(
        _ requests: Int, per period: Duration, proxies: Int = 0,
        where applies: @escaping @Sendable (Request) -> Bool = { _ in true }
    ) -> Middleware {
        precondition(proxies >= 0, "Zindari: the number of proxies cannot be negative")
        let counts = RequestCounts(requests: requests, period: period, capacity: 10_000)
        return Middleware { request, next in
            guard applies(request) else { return await next(request) }
            let client = request.clientAddress(behind: proxies)?.client
            guard let wait = await counts.wait(for: client, at: .now) else { return await next(request) }
            let message = "Too many requests. Please try again later."
            var response = Response(status: .tooManyRequests, text: message)
            // Whole seconds, rounded up: a client that comes back as told must be let in.
            let (seconds, rest) = wait.components
            response.headers["retry-after"] = "\(seconds + (rest > 0 ? 1 : 0))"
            return response
        }
    }
}

extension Request {
    /// Each proxy appends the address that it received the request from. So the client's address is the one that the first
    /// of the trusted `proxies` added, counted from the end. Anything before it may be invented by the client.
    func clientAddress(behind proxies: Int) -> IPAddress? {
        guard proxies > 0 else { return peerAddress.flatMap { IPAddress($0) } }
        // Bytes, so that no invented character can join with a comma that a proxy added.
        let forwarded = headers.fields.filter { $0.name == "x-forwarded-for" }.flatMap {
            $0.value.utf8.split(separator: UInt8(ascii: ","), omittingEmptySubsequences: false)
        }
        guard forwarded.count >= proxies else { return nil }
        let isSpace = { (byte: UInt8) in byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\t") }
        let entry = forwarded[forwarded.count - proxies].drop(while: isSpace).reversed().drop(while: isSpace)
        return IPAddress(String(decoding: entry.reversed(), as: UTF8.self))
    }
}
