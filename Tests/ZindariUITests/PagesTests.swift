import Testing
import ZindariUI

private let home = Route("/")
private let new = Route("/orders/new")
private let order = Route("/orders/{name}", String.self)
private let line = Route("/orders/{name}/{number}", String.self, Int.self)

private struct Shop: Component {
    let address: Computed<Address?>
    let onCleanup: () -> Void

    func body(in scope: Scope) -> Element {
        Heading("Shop")
        Pages(
            at: address,
            [
                Page(home) { Link("Open", to: order.address("a/b")) },
                Page(new) { Text("New") },
                Page(order) { name in OrderPage(name: name, onCleanup: onCleanup) },
                Page(line) { name, number in Text("\(name) line \(number)") },
            ]
        ) {
            Text("Not found")
        }
        Text("Footer")
    }
}

private struct OrderPage: Component {
    let name: String
    let onCleanup: () -> Void

    func body(in scope: Scope) -> Element {
        let presses = scope.signal(0)
        let _ = scope.onCleanup(onCleanup)
        Text("Order \(name)")
        Button(action: { presses.value += 1 }, label: { "Pressed \(presses.value)" })
    }
}

@Suite struct PagesTests {
    private let host = TreeHost()

    private func mount(at path: String, onCleanup: @escaping () -> Void = {}) -> Mounter<TreeHost> {
        let mounter = Mounter(host: host)
        mounter.mount(at: Address(parsing: path)) { Shop(address: $0, onCleanup: onCleanup) }
        return mounter
    }

    @Test(arguments: [
        ("/", ["Open"]), ("/orders/new", ["New"]), ("/orders/x", ["Order x", "Pressed 0"]),
        ("/orders/x/2", ["x line 2"]), ("/orders/x/y", ["Not found"]), ("/orders/", ["Not found"]),
    ])
    func showsThePageOfAnAddress(path: String, content: [String]) {
        let mounter = mount(at: path)
        #expect(host.lines() == ["Shop"] + content + ["Footer"])
        mounter.unmount()
    }

    @Test func linksCarryTheirAddress() throws {
        let mounter = mount(at: "/")
        let link = try #require(host.node(showing: "Open"))
        #expect(host.addresses[link]?.path == "/orders/a%2Fb")
        #expect(mounter.navigate(to: host.addresses[link]))
        #expect(host.lines() == ["Shop", "Order a/b", "Pressed 0", "Footer"])
    }

    @Test func aNewAddressStartsAFreshPageAndTheSameOneKeepsIt() throws {
        var cleanups = 0
        let mounter = mount(at: "/orders/a") { cleanups += 1 }
        mounter.dispatch(.press, to: try #require(host.node(showing: "Pressed 0")))
        #expect(mounter.navigate(to: order.address("a")))
        #expect(host.lines().contains("Pressed 1"))
        #expect(cleanups == 0)
        #expect(mounter.navigate(to: order.address("b")))
        #expect(host.lines() == ["Shop", "Order b", "Pressed 0", "Footer"])
        #expect(cleanups == 1)
        #expect(mounter.navigate(to: nil))
        #expect(host.lines() == ["Shop", "Not found", "Footer"])
        #expect(cleanups == 2)
    }

    @Test func anApplicationWithoutPagesLeavesNavigationToThePlatform() {
        let mounter = Mounter(host: host)
        mounter.mount(Content { Text("Only page") })
        #expect(!mounter.navigate(to: home.address()))
    }
}
