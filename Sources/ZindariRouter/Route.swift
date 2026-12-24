/// The form of an address, with the type of each value inside it.
///
/// ```swift
/// let orderPage = Route("/orders/{id}", Int64.self)
/// orderPage.address(42).path  // "/orders/42"
/// ```
/// Braces mark the values, in the order of the types. A pattern that does not fit its types stops the program.
public struct Route<Values>: Sendable {
    public let pattern: String
    private let parts: [RoutePart]
    private let write: @Sendable (Values) -> [String]
    private let read: @Sendable ([String]) -> Values?

    fileprivate init(
        _ pattern: String, count: Int, write: @escaping @Sendable (Values) -> [String],
        read: @escaping @Sendable ([String]) -> Values?
    ) {
        self.pattern = pattern
        parts = RoutePart.parse(pattern)
        self.write = write
        self.read = read
        guard parts.count(where: { $0 == .value }) == count else {
            fatalError("Zindari: the route \(pattern) needs one type for each value in braces")
        }
    }

    /// The values inside an address, or `nil` if it does not belong to this route.
    public func values(in address: Address) -> Values? {
        guard address.segments.count == parts.count else { return nil }
        var texts: [String] = []
        for (part, segment) in zip(parts, address.segments) {
            switch part {
            case .fixed(let text): guard text == segment else { return nil }
            case .value: texts.append(segment)
            }
        }
        return read(texts)
    }

    /// For code that works with routes of any form. Applications use `address(…)`.
    public func path(for values: Values) -> String { makeAddress(values).path }

    fileprivate func makeAddress(_ values: Values) -> Address {
        var texts = write(values).makeIterator()
        return Address(
            segments: parts.compactMap { part in
                switch part {
                case .fixed(let text): text
                case .value: texts.next()
                }
            })
    }
}

private enum RoutePart: Equatable, Sendable {
    case fixed(String)
    case value

    static func parse(_ pattern: String) -> [RoutePart] {
        guard pattern.first == "/" else {
            fatalError("Zindari: the route \(pattern) must start with a slash")
        }
        guard pattern != "/" else { return [] }
        return pattern.dropFirst().split(separator: "/", omittingEmptySubsequences: false).map { part in
            if part.count > 2, part.first == "{", part.last == "}" { return .value }
            guard !part.isEmpty, !part.contains(where: { $0 == "{" || $0 == "}" }) else {
                fatalError("Zindari: the route \(pattern) has an empty or incomplete part")
            }
            return .fixed(String(part))
        }
    }
}

// MARK: Number of values

// Swift can express any number of types at once, but not in Embedded Swift. Hence one extension for each number.

extension Route where Values == Void {
    public init(_ pattern: String) {
        self.init(pattern, count: 0, write: { _ in [] }, read: { _ in () })
    }

    public func address() -> Address { makeAddress(()) }
}

extension Route where Values: RouteParameter {
    public init(_ pattern: String, _ type: Values.Type) {
        self.init(pattern, count: 1, write: { [$0.routeText] }, read: { Values(routeText: $0[0]) })
    }

    public func address(_ value: Values) -> Address { makeAddress(value) }
}

extension Route {
    public init<First: RouteParameter, Second: RouteParameter>(
        _ pattern: String, _ first: First.Type, _ second: Second.Type
    ) where Values == (First, Second) {
        self.init(pattern, count: 2, write: { [$0.0.routeText, $0.1.routeText] }) { texts in
            guard let first = First(routeText: texts[0]), let second = Second(routeText: texts[1]) else {
                return nil
            }
            return (first, second)
        }
    }

    public func address<First, Second>(_ first: First, _ second: Second) -> Address
    where Values == (First, Second) {
        makeAddress((first, second))
    }

    public init<First: RouteParameter, Second: RouteParameter, Third: RouteParameter>(
        _ pattern: String, _ first: First.Type, _ second: Second.Type, _ third: Third.Type
    ) where Values == (First, Second, Third) {
        self.init(pattern, count: 3, write: { [$0.0.routeText, $0.1.routeText, $0.2.routeText] }) { texts in
            guard let first = First(routeText: texts[0]), let second = Second(routeText: texts[1]),
                let third = Third(routeText: texts[2])
            else { return nil }
            return (first, second, third)
        }
    }

    public func address<First, Second, Third>(_ first: First, _ second: Second, _ third: Third) -> Address
    where Values == (First, Second, Third) {
        makeAddress((first, second, third))
    }
}
