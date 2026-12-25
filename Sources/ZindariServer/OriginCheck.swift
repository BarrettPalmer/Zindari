/// Refuses requests that another website makes a browser send, because the browser adds the user's cookies to them.
struct OriginCheck: Sendable {
    /// Other origins that may send requests, such as `https://admin.example`.
    let trusted: Set<String>

    func check(_ request: Request) throws {
        // These must not change anything, so an answer that the other website cannot read does no harm.
        guard ![.get, .head, .options].contains(request.method), !isAllowed(request) else { return }
        throw RequestError(.forbidden, "This request came from another website")
    }

    private func isAllowed(_ request: Request) -> Bool {
        let origin = request.headers["origin"]
        if let origin, trusted.contains(origin) { return true }
        // Browsers set this header themselves. `none` means that the user started the request, not a website.
        if let site = request.headers["sec-fetch-site"] { return site == "same-origin" || site == "none" }
        if let origin { return isSameHost(origin, as: request.headers["host"]) }
        // Programs other than browsers send neither. They need no cookies, and with cookies the sender is unclear.
        return request.headers["cookie"] == nil
    }

    private func isSameHost(_ origin: String, as host: String?) -> Bool {
        guard let host else { return false }
        return ["http://", "https://"].contains { origin.lowercased() == $0 + host.lowercased() }
    }
}
