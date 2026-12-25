import ZindariNetworking
import ZindariUI

struct OrderPage: Component {
    let id: Int64
    let client: EndpointClient
    let order: Order?

    func body(in scope: Scope) -> Element {
        let request = client.request(findOrder, in: scope, initial: order)
        let _ = order == nil ? request.send(id) : ()
        Heading("Order \(id)")
        Problem { request.state.failure }
        Show(when: { request.state.value != nil }) {
            Text { request.state.value?.title ?? "" }
        }
        Link("All orders", to: homePage.address())
    }
}
