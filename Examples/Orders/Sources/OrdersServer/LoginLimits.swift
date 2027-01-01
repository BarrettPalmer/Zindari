import OrdersShared
import ZindariServer

/// How much one client may do while logging in, each hour. `LoginCodes` limits each address; these limits stop one client
/// that uses many addresses. Users who share an address, as in an office, share these amounts.
struct LoginLimits: Equatable {
    var codes = 20
    var attempts = 60
    /// Trusted proxies in front of the server.
    var proxies = 0

    /// Reads `LOGIN_CODES_PER_HOUR`, `LOGIN_ATTEMPTS_PER_HOUR` and `TRUSTED_PROXIES`.
    init(environment: [String: String]) throws {
        let read = { (name: String, lowest: Int, standard: Int) in
            guard let text = environment[name] else { return standard }
            guard let number = Int(text), number >= lowest else {
                throw SettingsError(description: "\(name) must be a number of at least \(lowest)")
            }
            return number
        }
        codes = try read("LOGIN_CODES_PER_HOUR", 1, codes)
        attempts = try read("LOGIN_ATTEMPTS_PER_HOUR", 1, attempts)
        proxies = try read("TRUSTED_PROXIES", 0, proxies)
    }

    var middleware: [Middleware] {
        let limit = { (number: Int, path: Route<Void>) in
            Middleware.limit(number, per: .seconds(60 * 60), proxies: proxies) { request in
                // Another website can make a visitor's browser send requests. They are refused later, as no other origin is
                // trusted here, and must not use up the visitor's allowance.
                let site = request.headers["sec-fetch-site"] ?? "none"
                return (site == "same-origin" || site == "none") && request.method == .post
                    && request.address.flatMap(path.values) != nil
            }
        }
        return [limit(codes, requestCode.route), limit(attempts, logIn.route)]
    }
}
