import Testing

@testable import ZindariSignals

@Suite struct LargeGraphTests {
    @Test func onlyReadersOfAChangedSignalRun() {
        let scope = Scope()
        defer { scope.dispose() }
        let signals = (0..<50_000).map { scope.signal($0) }
        for signal in signals { scope.effect { _ = signal.value } }
        scope.runtime.resetMetrics()
        signals[25_000].value = -1
        #expect(scope.runtime.metrics.effectExecutions == 1)
    }

    @Test func layeredDiamondsEvaluateEachValueOnce() {
        let scope = Scope()
        defer { scope.dispose() }
        let source = scope.signal(1)
        var layer = (0..<10).map { _ in scope.computed { source.value } }
        for _ in 0..<50 {
            let previous = layer
            layer = previous.map { _ in scope.computed { previous.reduce(0) { max($0, $1.value) } + 1 } }
        }
        let last = layer
        scope.effect { for value in last { _ = value.value } }
        scope.runtime.resetMetrics()
        source.value = 2
        #expect(scope.runtime.metrics.computedEvaluations == 510)
        #expect(last.allSatisfy { $0.peek() == 52 })
    }

    @Test func disposalReleasesEverythingThatAGraphCaptured() {
        weak var captured: Token?
        for _ in 0..<1000 {
            let scope = Scope()
            let token = Token()
            captured = token
            let source = scope.signal(0)
            let doubled = scope.computed { source.value * 2 + token.value }
            scope.effect { _ = doubled.value }
            scope.scopedEffect { inner in inner.effect { _ = source.value + token.value } }
            source.value = 1
            scope.dispose()
        }
        #expect(captured == nil)
    }
}

private final class Token {
    let value = 0
}
