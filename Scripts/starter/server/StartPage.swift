import ZindariNetworking
import ZindariUI

/// Runs on the server for the first page, and in the browser from then on.
public struct StartPage: Component {
    private let client: EndpointClient
    private let greeting: Greeting

    public init(client: EndpointClient, greeting: Greeting) {
        self.client = client
        self.greeting = greeting
    }

    public func body(in scope: Scope) -> Element {
        let request = client.request(findGreeting, in: scope, initial: greeting)

        VStack {
            Heading("Starter")
            Text { request.state.value?.message ?? "" }
            Button("Ask the server") { request.send() }
            Show(when: { request.state.failure != nil }) {
                Text("The server did not answer.")
            }
            Counter()
        }
    }
}
