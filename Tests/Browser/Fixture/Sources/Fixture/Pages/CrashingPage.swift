import ZindariWeb

struct CrashingPage: Component {
    static let route = Route("/crash")

    func body(in scope: Scope) -> Element {
        stop()
    }

    private func stop() -> Element {
        fatalError("a page that cannot be shown")
    }
}
