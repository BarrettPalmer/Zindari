/// Text that leads to another page of the application.
public struct Link: Component {
    private let label: TextContent
    private let address: Address

    public init(_ label: String, to address: Address) {
        self.label = .fixed(label)
        self.address = address
    }

    public init(to address: Address, label: @escaping () -> String) {
        self.label = .reactive(label)
        self.address = address
    }

    public func body(in scope: Scope) -> Element {
        return .link(label: label, address: address)
    }
}

/// Content for all addresses of one route.
public struct Page {
    fileprivate let content: (Address) -> Element?

    public init<Values>(_ route: Route<Values>, @ElementBuilder content: @escaping (Values) -> Element) {
        self.content = { address in route.values(in: address).map(content) }
    }
}

/// Shows the first page whose route fits the current address, and `otherwise` if none does.
///
/// Every new address creates its page again, so a page starts with fresh state. Put a fixed route such as `/orders/new`
/// before one that also accepts it, such as `/orders/{name}`.
public struct Pages: Component {
    private let address: Computed<Address?>
    private let pages: [Page]
    private let alternative: () -> Element

    public init(
        at address: Computed<Address?>, _ pages: [Page],
        @ElementBuilder otherwise alternative: @escaping () -> Element
    ) {
        self.address = address
        self.pages = pages
        self.alternative = alternative
    }

    public func body(in scope: Scope) -> Element {
        var visit = 0
        return .dynamic { [address, pages, alternative] in
            let current = address.value
            visit += 1
            return [KeyedElement(key: visit) { _ in content(at: current, of: pages) ?? alternative() }]
        }
    }

    private func content(at address: Address?, of pages: [Page]) -> Element? {
        guard let address else { return nil }
        for page in pages {
            if let element = page.content(address) { return element }
        }
        return nil
    }
}
