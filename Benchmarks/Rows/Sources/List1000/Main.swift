import RowsShared
import ZindariWeb

@main
struct Main {
    static func main() {
        WebApplication.run(ListApp(count: 1000))
    }
}
