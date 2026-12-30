import ZindariWeb

struct StartPage: Component {
    func body(in scope: Scope) -> Element {
        VStack {
            Heading("Starter")
            Counter()
        }
    }
}

@main
struct Main {
    static func main() {
        // The browser API exists in web builds only. Tests run natively.
        #if os(WASI)
            WebApplication.run(StartPage())
        #endif
    }
}
