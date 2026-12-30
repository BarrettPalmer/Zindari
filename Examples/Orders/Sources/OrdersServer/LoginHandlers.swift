import OrdersShared
import ZindariServer

private func readAddress(_ text: String) throws -> EmailAddress {
    guard let address = EmailAddress(text) else {
        throw RequestError(.unprocessableContent, "Please enter an email address such as name@example.com.")
    }
    return address
}

/// The address is the user. Whoever proves that an address is theirs has an account, so there is nothing to register.
func loginHandlers(with codes: LoginCodes) -> [Handler] {
    [
        Handler(requestCode) { call in
            let address = try readAddress(call.input.address)
            return PendingLogin(id: try await codes.send(to: address), address: address.text)
        },
        Handler(logIn) { call in
            let pending = call.input.pending
            let address = try readAddress(pending.address)
            try await codes.confirm(call.input.code, id: pending.id, address: address)
            try await call.request.session.logIn(as: address.text)
            return Nothing()
        },
        Handler(logOut) { call in
            try await call.request.session.logOut()
            return Nothing()
        },
    ]
}

@Sendable func loginEmail(to recipient: EmailAddress, code: String) -> EmailMessage {
    let advice =
        "It is valid for 10 minutes. Never give it to anybody. If you did not ask for it, ignore this message."
    return EmailMessage(
        to: recipient, subject: "Your code for Orders", text: "Your code is \(code). \(advice)",
        html: "<p>Your code is <strong>\(code)</strong>.</p><p>\(advice)</p>")
}
