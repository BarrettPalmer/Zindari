import ZindariWeb

struct OrderLinePage: Component {
    static let route = Route("/orders/{name}/lines/{number}", String.self, Int.self)

    let name: String
    let number: Int

    func body(in scope: Scope) -> Element {
        Heading("Line \(number) of order \(name)")
    }
}
