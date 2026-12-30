import ZindariWeb

struct StartPage: Component {
    static let route = Route("/start")

    let context: PageContext

    func body(in scope: Scope) -> Element {
        Heading("Start page")
        Text { "Favourite order: \(context.favourite.value)" }
    }
}
