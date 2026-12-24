import Testing
import ZindariSignals

@Suite struct SchedulingTests {
    let scope = Scope()

    @Test func batchCoalescesEffects() {
        let first = scope.signal(1)
        let second = scope.signal(1)
        var seen: [Int] = []
        scope.effect { seen.append(first.value + second.value) }
        scope.runtime.batch {
            first.value = 10
            scope.runtime.batch { second.value = 20 }
            #expect(seen == [2])
        }
        #expect(seen == [2, 30])
    }

    @Test func computedIsCurrentInsideBatch() {
        let count = scope.signal(1)
        let doubled = scope.computed { count.value * 2 }
        #expect(doubled.value == 2)
        scope.runtime.batch {
            count.value = 4
            #expect(doubled.value == 8)
        }
    }

    @Test func effectsRunInCreationOrder() {
        let trigger = scope.signal(0)
        let isLateSubscriber = scope.signal(false)
        var order: [String] = []
        scope.effect {
            if isLateSubscriber.value { _ = trigger.value }
            order.append("first")
        }
        scope.effect {
            _ = trigger.value
            order.append("second")
        }
        isLateSubscriber.value = true
        order.removeAll()
        trigger.value = 1
        #expect(order == ["first", "second"])
    }

    @Test func writesFromEffectsSettleBeforeReturning() {
        let source = scope.signal(1)
        let copy = scope.signal(0)
        var seen: [Int] = []
        scope.effect { copy.value = source.value }
        scope.effect { seen.append(copy.value) }
        source.value = 5
        #expect(copy.peek() == 5)
        #expect(seen == [1, 5])
    }

    @Test func untrackedWriteInsideEffectWaitsForTheEffect() {
        let trigger = scope.signal(0)
        let target = scope.signal(0)
        var events: [String] = []
        scope.effect { events.append("target \(target.value)") }
        scope.effect {
            let value = trigger.value
            scope.runtime.untracked { target.value = value }
            events.append("trigger done")
        }
        events.removeAll()
        trigger.value = 1
        #expect(events == ["trigger done", "target 1"])
    }

    @Test func runawayEffectIsReportedAndRuntimeRecovers() {
        var failures: [ReactiveError] = []
        scope.onError { if let error = $0 as? ReactiveError { failures.append(error) } }
        let isLooping = scope.signal(false)
        let count = scope.signal(0)
        scope.effect { if isLooping.value { count.value = count.value + 1 } }
        isLooping.value = true
        #expect(failures == [.runawayEffects(limit: 100)])

        let other = scope.signal(0)
        var seen: [Int] = []
        scope.effect { seen.append(other.value) }
        other.value = 1
        #expect(seen == [0, 1])
    }
}
