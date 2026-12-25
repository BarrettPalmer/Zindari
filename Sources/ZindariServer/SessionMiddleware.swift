extension Middleware {
    /// Gives every request a `session`, kept in `store` and connected to the browser by a cookie.
    ///
    /// Scripts cannot read the cookie, and other websites cannot make a browser send it with a request that changes
    /// something. `isSecure: false` also sends it without encryption; use that only for development on one computer.
    public static func sessions(
        in store: any SessionStore, lifetime: Duration = .seconds(14 * 24 * 60 * 60), isSecure: Bool = true
    ) -> Middleware {
        // Browsers accept this prefix only from the host itself, over HTTPS. A subdomain cannot plant such a cookie.
        let name = isSecure ? "__Host-session" : "session"
        let attributes = "; Path=/; HttpOnly; SameSite=Lax" + (isSecure ? "; Secure" : "")
        return Middleware { request, next in
            var request = request
            let id = request.cookie(name).flatMap { Session.isID($0) ? $0 : nil }
            let session = Session(id: id, store: store, lifetime: lifetime)
            request[Session.self] = session
            var response = await next(request)
            switch await session.change {
            case nil: return response
            case .begun(let id):
                let age = lifetime.components.seconds
                response.headers.add("\(name)=\(id); Max-Age=\(age)\(attributes)", for: "set-cookie")
            case .ended:
                response.headers.add("\(name)=; Max-Age=0\(attributes)", for: "set-cookie")
            }
            // A stored copy would log somebody else in.
            response.headers["cache-control"] = "no-store"
            return response
        }
    }
}

extension Request {
    /// Fails if the application has no `Middleware.sessions(in:)`.
    public var session: Session {
        get throws {
            guard let session = self[Session.self] else { throw MissingSessions() }
            return session
        }
    }

    func cookie(_ name: String) -> String? {
        for field in headers.fields where field.name == "cookie" {
            for pair in field.value.split(separator: ";") {
                let parts = pair.drop { $0 == " " }.split(
                    separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
                if parts.count == 2, parts[0] == name { return String(parts[1]) }
            }
        }
        return nil
    }
}

private struct MissingSessions: Error, CustomStringConvertible {
    let description = "Zindari: the application needs Middleware.sessions(in:)"
}
