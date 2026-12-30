import ZindariNetworking
import ZindariUI

/// Asks for an address, then for the code that was sent there.
struct LoginForm: Component {
    let user: Signal<String?>
    let client: EndpointClient

    func body(in scope: Scope) -> Element {
        let pending = scope.signal(PendingLogin?.none)
        Heading("Log in")
        Show(when: { pending.value != nil }) {
            CodeForm(pending: pending, user: user, client: client)
        } otherwise: {
            AddressForm(pending: pending, client: client)
        }
    }
}

private struct AddressForm: Component {
    let pending: Signal<PendingLogin?>
    let client: EndpointClient

    func body(in scope: Scope) -> Element {
        let request = client.request(requestCode, in: scope)
        let address = scope.signal("")
        let _ = scope.effect {
            if case .loaded(let login) = request.state { pending.value = login }
        }
        TextField("Email address", text: address)
        Button("Send code") { request.send(CodeRequest(address: address.value)) }
        Problem { request.state.failure }
    }
}

private struct CodeForm: Component {
    let pending: Signal<PendingLogin?>
    let user: Signal<String?>
    let client: EndpointClient

    func body(in scope: Scope) -> Element {
        let login = client.request(logIn, in: scope)
        let code = scope.signal("")
        let _ = scope.effect {
            if case .loaded = login.state { user.value = pending.peek()?.address }
        }
        Text { "We sent a code to \(pending.value?.address ?? ""). It is valid for 10 minutes." }
        TextField("Code", text: code)
        Button("Log in") {
            guard let known = pending.peek() else { return }
            login.send(Login(known, code: code.value))
        }
        Problem { login.state.failure }
        Button("Start again") { pending.value = nil }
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
