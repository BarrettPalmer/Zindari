import StarterShared
import ZindariWeb

@main
struct Main {
    static func main() {
        // The browser API exists in web builds only.
        #if os(WASI)
            WebApplication.run(with: Greeting.self) { StartPage(client: .browser, greeting: $0) }
        #endif
    }
}
