import OrdersShared
import ZindariWeb

@main
struct Main {
    static func main() {
        #if os(WASI)
            WebApplication.run(with: StartData.self) { address, start in
                OrdersApp(address: address, client: .browser, start: start)
            }
        #endif
    }
}
