import ZindariNetworking
import ZindariUI

/// Runs on the server for the first page, and in the browser from then on.
public struct OrdersApp: Component {
    private let address: Computed<Address?>
    private let client: EndpointClient
    private let start: InitialData<StartData>

    public init(address: Computed<Address?>, client: EndpointClient, start: InitialData<StartData>) {
        self.address = address
        self.client = client
        self.start = start
    }

    public func body(in scope: Scope) -> Element {
        let data = start.take()
        let known = InitialData(data)
        let user = scope.signal(data?.user)
        Show(when: { user.value != nil }) {
            Account(user: user, client: client)
            Pages(
                at: address,
                [
                    Page(homePage) { OrdersPage(client: client, known: known.take()??.orders) },
                    Page(orderPage) { OrderPage(id: $0, client: client, order: known.take()??.order) },
                ]
            ) {
                Heading("There is no such page")
                Link("All orders", to: homePage.address())
            }
        } otherwise: {
            LoginForm(user: user, client: client)
        }
    }
}
