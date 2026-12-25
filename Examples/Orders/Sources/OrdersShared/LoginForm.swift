import ZindariNetworking
import ZindariUI

struct LoginForm: Component {
    let user: Signal<String?>
    let client: EndpointClient

    func body(in scope: Scope) -> Element {
        let login = client.request(logIn, in: scope)
        let name = scope.signal("")
        let _ = scope.effect {
            if case .loaded = login.state { user.value = name.peek() }
        }
        Heading("Log in")
        TextField("Your name", text: name)
        Button("Log in") { login.send(Login(name: name.value)) }
        Problem { login.state.failure }
    }
}

struct Account: Component {
    let user: Signal<String?>
    let client: EndpointClient

    func body(in scope: Scope) -> Element {
        let logout = client.request(logOut, in: scope)
        let _ = scope.effect {
            if case .loaded = logout.state { user.value = nil }
        }
        HStack {
            Text { user.value ?? "" }
            Button("Log out") { logout.send() }
        }
        Problem { logout.state.failure }
    }
}
