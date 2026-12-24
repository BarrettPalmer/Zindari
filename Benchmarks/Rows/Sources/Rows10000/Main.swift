import RowsShared
import ZindariWeb

@main
struct Main {
    static func main() {
        WebApplication.run(RowsApp(count: 10000))
    }
}
