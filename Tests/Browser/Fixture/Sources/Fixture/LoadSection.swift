import ZindariWeb

/// Builds large reactive graphs and reports what they compute.
struct LoadSection: Component {
    func body(in scope: Scope) -> Element {
        let result = scope.signal("none")
        Text { "Graph result: \(result.value)" }
        Button("Build a wide graph") { result.value = wideGraph(width: 20_000) }
        Button("Build a deep graph") { result.value = deepGraph(depth: 500) }
    }

    /// One signal with many readers.
    private func wideGraph(width: Int) -> String {
        let scope = Scope()
        defer { scope.dispose() }
        let source = scope.signal(1)
        let total = Total()
        for _ in 0..<width { scope.effect { total.value += source.value } }
        source.value = 2
        return "wide \(total.value)"
    }

    /// A chain in which every value reads the one before it.
    private func deepGraph(depth: Int) -> String {
        let scope = Scope()
        defer { scope.dispose() }
        let source = scope.signal(0)
        var last = scope.computed { source.value }
        for _ in 1..<depth {
            let previous = last
            last = scope.computed { previous.value + 1 }
        }
        let first = last.value
        source.value = 1
        return "deep \(first) \(last.value)"
    }
}

private final class Total {
    var value = 0
}
