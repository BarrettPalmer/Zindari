import ZindariWeb

/// What the application gives to its pages.
struct PageContext {
    let favourite: Signal<String>
}

/// Shows the pages in the folder `Pages`.
struct PagesSection: Component {
    let address: Computed<Address?>

    func body(in scope: Scope) -> Element {
        let context = PageContext(favourite: scope.signal("none"))
        HStack {
            Link("Start", to: StartPage.route.address())
            Link("Order 7", to: OrderPage.route.address("7"))
            Link("Recent orders", to: RecentOrdersPage.route.address())
            Link("Line 2", to: OrderLinePage.route.address("7", 2))
            Link("Unusual order", to: OrderPage.route.address("../a?b#é//%2F"))
            Link("Crashing page", to: CrashingPage.route.address())
        }
        Pages(at: address, Page.discovered(context: context)) {
            Text("No page has this address")
        }
    }
}
