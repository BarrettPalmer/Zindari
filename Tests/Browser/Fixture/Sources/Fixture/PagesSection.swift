import ZindariWeb

private let start = Route("/start")
private let order = Route("/orders/{name}", String.self)
private let crash = Route("/crash")

struct PagesSection: Component {
    let address: Computed<Address?>

    func body(in scope: Scope) -> Element {
        HStack {
            Link("Start", to: start.address())
            Link("Order 7", to: order.address("7"))
            Link("Unusual order", to: order.address("../a?b#é//%2F"))
            Link("Crashing page", to: crash.address())
        }
        Pages(
            at: address,
            [
                Page(start) { Heading("Start page") },
                Page(order) { OrderPage(name: $0) },
                Page(crash) { CrashingPage() },
            ]
        ) {
            Text("No page has this address")
        }
    }
}

private struct OrderPage: Component {
    let name: String

    func body(in scope: Scope) -> Element {
        let count = scope.signal(1)
        Heading("Order \(name)")
        Button(action: { count.value += 1 }, label: { "Order count: \(count.value)" })
    }
}

private struct CrashingPage: Component {
    func body(in scope: Scope) -> Element {
        stop()
    }

    private func stop() -> Element {
        fatalError("a page that cannot be shown")
    }
}
