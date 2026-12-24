import Testing
import ZindariSignals

private struct SampleError: Error, Equatable {}

private final class LifetimeProbe {}

@Suite struct LifecycleTests {
    let scope = Scope()

    @Test func disposedScopeStopsEffects() {
        let count = scope.signal(0)
        let child = scope.makeChild()
        var runs = 0
        child.effect {
            _ = count.value
            runs += 1
        }
        child.dispose()
        count.value = 1
        #expect(runs == 1)
    }

    @Test func cleanupRunsBeforeRerunAndOnDispose() {
        let count = scope.signal(0)
        var events: [String] = []
        scope.scopedEffect { run in
            let value = count.value
            events.append("run \(value)")
            run.onCleanup { events.append("clean \(value)") }
        }
        count.value = 1
        scope.dispose()
        #expect(events == ["run 0", "clean 0", "run 1", "clean 1"])
    }

    @Test func nestedEffectsAreReplacedNotAccumulated() {
        let outer = scope.signal(0)
        let inner = scope.signal(0)
        var innerRuns = 0
        scope.scopedEffect { run in
            _ = outer.value
            run.effect {
                _ = inner.value
                innerRuns += 1
            }
        }
        outer.value = 1
        outer.value = 2
        innerRuns = 0
        inner.value = 1
        #expect(innerRuns == 1)
    }

    @Test func effectMayDisposeItsOwnScope() {
        let count = scope.signal(0)
        let child = scope.makeChild()
        var runs = 0
        child.effect {
            runs += 1
            if count.value == 1 { child.dispose() }
            _ = count.value
        }
        count.value = 1
        count.value = 2
        #expect(runs == 2)
    }

    @Test func childrenDisposeInReverseOrder() {
        var order: [Int] = []
        for index in 0..<20 {
            scope.makeChild().onCleanup { order.append(index) }
        }
        scope.dispose()
        #expect(order == Array((0..<20).reversed()))
    }

    @Test func disposedScopeIsInert() {
        scope.dispose()
        var effectRan = false
        var cleanupRan = false
        scope.effect { effectRan = true }
        scope.onCleanup { cleanupRan = true }
        #expect(!effectRan)
        #expect(cleanupRan)
        #expect(scope.makeChild().isDisposed)
    }

    @Test func disposedComputedStillReturnsCurrentValues() {
        let child = scope.makeChild()
        let count = scope.signal(1)
        let doubled = child.computed { count.value * 2 }
        #expect(doubled.value == 2)
        child.dispose()
        count.value = 3
        #expect(doubled.value == 6)
    }

    @Test func disposalReleasesCapturedObjects() {
        weak var probe: LifetimeProbe?
        let root = Scope()
        do {
            let object = LifetimeProbe()
            probe = object
            let count = root.signal(0)
            let derived = root.computed {
                withExtendedLifetime(object) { count.value }
            }
            root.scopedEffect { run in
                _ = derived.value
                run.onCleanup { _ = object }
            }
            count.value = 1
        }
        #expect(probe != nil)
        root.dispose()
        #expect(probe == nil)
    }

    @Test func errorsReachTheNearestHandlerAndEffectRecovers() {
        var outerErrors = 0
        var innerErrors: [SampleError] = []
        scope.onError { _ in outerErrors += 1 }
        let child = scope.makeChild()
        child.onError { if let error = $0 as? SampleError { innerErrors.append(error) } }
        let shouldFail = child.signal(false)
        var successes = 0
        child.effect {
            if shouldFail.value { throw SampleError() }
            successes += 1
        }
        shouldFail.value = true
        shouldFail.value = false
        #expect(innerErrors == [SampleError()])
        #expect(outerErrors == 0)
        #expect(successes == 2)
    }
}

#if os(macOS) || os(Linux) || os(Windows)
    @Suite struct MisuseTests {
        @Test func circularComputedValuesTrap() async {
            await #expect(processExitsWith: .failure) {
                final class Holder { var value: Computed<Int>? }
                let scope = Scope()
                let holder = Holder()
                let first = scope.computed { (holder.value?.value ?? 0) + 1 }
                holder.value = scope.computed { first.value + 1 }
                _ = first.value
            }
        }

        @Test func writingInsideComputedTraps() async {
            await #expect(processExitsWith: .failure) {
                let scope = Scope()
                let count = scope.signal(0)
                let impure = scope.computed {
                    count.value = 1
                    return 0
                }
                _ = impure.value
            }
        }
    }
#endif
