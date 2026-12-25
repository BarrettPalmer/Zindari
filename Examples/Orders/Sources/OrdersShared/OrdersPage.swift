import ZindariNetworking
import ZindariUI

struct OrdersPage: Component {
    let client: EndpointClient
    /// The orders that came with the page, if any.
    let known: [Order]?

    func body(in scope: Scope) -> Element {
        let orders = client.request(listOrders, in: scope, initial: known)
        let creation = client.request(createOrder, in: scope)
        let deletion = client.request(deleteOrder, in: scope)
        let title = scope.signal("")
        let _ = known == nil ? orders.send() : ()
        let _ = scope.effect {
            guard case .loaded = creation.state else { return }
            title.value = ""
            orders.send()
        }
        let _ = scope.effect {
            if case .loaded = deletion.state { orders.send() }
        }

        Heading("Orders")
        TextField("Title", text: title)
        Button("Add order") { creation.send(NewOrder(title: title.value)) }
        Problem { creation.state.failure ?? deletion.state.failure ?? orders.state.failure }
        Button("Reload") { orders.send() }
        Show(when: { orders.state.isLoading }) { Text("Loading") }
        VStack {
            ForEach({ orders.state.value ?? [] }, id: { $0.id }) { order in
                HStack {
                    Link(to: orderPage.address(order.value.id)) { order.value.title }
                    Button(
                        action: { deletion.send(order.value.id) }, label: { "Delete \(order.value.title)" })
                }
            }
        }
    }
}

struct Problem: Component {
    let failure: () -> RequestFailure?

    func body(in scope: Scope) -> Element {
        Show(when: { failure() != nil }) {
            Text { failure().map(describe) ?? "" }
        }
    }

    private func describe(_ failure: RequestFailure) -> String {
        switch failure {
        case .unreachable: "The server cannot be reached."
        case .refused(_, let message) where !message.isEmpty: message
        case .refused, .unreadable: "Something went wrong."
        }
    }
}
