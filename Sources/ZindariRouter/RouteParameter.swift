/// A value that can be part of an address.
///
/// `init(routeText:)` must accept only the exact text that `routeText` produces. Otherwise one page has several addresses.
public protocol RouteParameter: Sendable {
    init?(routeText: String)
    var routeText: String { get }
}

extension String: RouteParameter {
    public init?(routeText: String) {
        self = routeText
    }

    public var routeText: String { self }
}

/// Browsers have a 32-bit `Int`. Use `Int64` for identifiers that can be larger.
extension Int: RouteParameter {
    public init?(routeText: String) {
        guard let value = Int(routeText), value.routeText == routeText else { return nil }
        self = value
    }

    public var routeText: String { "\(self)" }
}

extension Int64: RouteParameter {
    public init?(routeText: String) {
        guard let value = Int64(routeText), value.routeText == routeText else { return nil }
        self = value
    }

    public var routeText: String { "\(self)" }
}
