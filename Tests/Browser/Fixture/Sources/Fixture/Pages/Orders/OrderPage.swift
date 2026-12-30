import ZindariWeb

struct OrderPage: Component {
    static let route = Route("/orders/{name}", String.self)

    let name: String
    let context: PageContext

    func body(in scope: Scope) -> Element {
        let count = scope.signal(1)
        Heading("Order \(name)")
        Button(action: { count.value += 1 }, label: { "Order count: \(count.value)" })
        Button("Make favourite") { context.favourite.value = name }
    }
}
