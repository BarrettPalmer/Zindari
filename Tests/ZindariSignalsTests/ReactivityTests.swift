import Testing
import ZindariSignals

@Suite struct ReactivityTests {
    let scope = Scope()

    @Test func effectRunsImmediatelyAndAfterEachChange() {
        let count = scope.signal(0)
        var seen: [Int] = []
        scope.effect { seen.append(count.value) }
        count.value = 1
        count.value = 2
        #expect(seen == [0, 1, 2])
    }

    @Test func equalWriteDoesNothing() {
        let count = scope.signal(1)
        var runs = 0
        scope.effect {
            _ = count.value
            runs += 1
        }
        count.value = 1
        #expect(runs == 1)
    }

    @Test func customEqualityControlsChangeDetection() {
        let point = scope.signal((x: 0, y: 0), isEqual: { $0.x == $1.x })
        var runs = 0
        scope.effect {
            _ = point.value
            runs += 1
        }
        point.value = (0, 9)
        #expect(runs == 1)
        point.value = (1, 9)
        #expect(runs == 2)
    }

    @Test func computedIsLazyAndCached() {
        let count = scope.signal(2)
        var evaluations = 0
        let doubled = scope.computed {
            evaluations += 1
            return count.value * 2
        }
        #expect(evaluations == 0)
        #expect(doubled.value == 4)
        #expect(doubled.value == 4)
        #expect(evaluations == 1)
        count.value = 5
        #expect(evaluations == 1)
        #expect(doubled.value == 10)
        #expect(evaluations == 2)
    }

    @Test func unchangedComputedDoesNotNotify() {
        let count = scope.signal(1)
        let isPositive = scope.computed { count.value > 0 }
        var runs = 0
        scope.effect {
            _ = isPositive.value
            runs += 1
        }
        count.value = 2
        #expect(runs == 1)
        count.value = -1
        #expect(runs == 2)
    }

    @Test func diamondUpdatesOnceWithConsistentValues() {
        let base = scope.signal(1)
        let left = scope.computed { base.value + 1 }
        let right = scope.computed { base.value * 10 }
        var seen: [String] = []
        scope.effect { seen.append("\(left.value),\(right.value)") }
        base.value = 2
        #expect(seen == ["2,10", "3,20"])
    }

    @Test func unrelatedEffectsDoNotRun() {
        let first = scope.signal(0)
        let second = scope.signal(0)
        var secondRuns = 0
        scope.effect { _ = first.value }
        scope.effect {
            _ = second.value
            secondRuns += 1
        }
        first.value = 1
        #expect(secondRuns == 1)
    }

    @Test func dynamicDependenciesAreDropped() {
        let useFirst = scope.signal(true)
        let first = scope.signal("a")
        let second = scope.signal("b")
        var seen: [String] = []
        scope.effect { seen.append(useFirst.value ? first.value : second.value) }
        second.value = "b2"
        #expect(seen == ["a"])
        useFirst.value = false
        first.value = "a2"
        #expect(seen == ["a", "b2"])
        second.value = "b3"
        #expect(seen == ["a", "b2", "b3"])
    }

    @Test func untrackedAndPeekDoNotSubscribe() {
        let count = scope.signal(0)
        let doubled = scope.computed { count.value * 2 }
        var runs = 0
        scope.effect {
            _ = scope.runtime.untracked { count.value }
            _ = count.peek() + doubled.peek()
            runs += 1
        }
        count.value = 1
        #expect(runs == 1)
    }

    @Test func deepInvalidationIsIterative() {
        let base = scope.signal(0)
        var last = scope.computed { base.value }
        for _ in 0..<500 {
            let previous = last
            last = scope.computed { previous.value + 1 }
            _ = last.value
        }
        base.value = 1
        #expect(last.value == 501)
    }

    @Test func metricsCountWork() {
        let count = scope.signal(0)
        let doubled = scope.computed { count.value * 2 }
        scope.effect { _ = doubled.value }
        scope.runtime.resetMetrics()
        count.value = 1
        var expected = ReactiveMetrics()
        expected.signalReads = 1
        expected.signalWrites = 1
        expected.computedEvaluations = 1
        expected.effectExecutions = 1
        #expect(scope.runtime.metrics == expected)
    }
}
