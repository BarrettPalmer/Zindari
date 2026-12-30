import ZindariWeb

/// Its address also fits `OrderPage`, whose file comes first.
struct RecentOrdersPage: Component {
    static let route = Route("/orders/recent")

    func body(in scope: Scope) -> Element {
        Heading("Recent orders")
    }
}
