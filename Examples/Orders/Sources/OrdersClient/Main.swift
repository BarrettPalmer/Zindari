import OrdersShared
import ZindariWeb

@main
struct Main {
    static func main() {
        #if os(WASI)
            WebApplication.run(OrdersPage(client: .browser))
        #endif
    }
}
