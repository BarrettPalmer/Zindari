/// A directed dependency edge. Its position in the source's list makes unlinking constant time.
final class DependencyEdge {
    let source: ReactiveSource
    let observer: ReactiveObserver
    var indexInSource: Int
    var seenVersion: UInt64

    init(source: ReactiveSource, observer: ReactiveObserver, indexInSource: Int) {
        self.source = source
        self.observer = observer
        self.indexInSource = indexInSource
        self.seenVersion = source.version
    }
}

/// Anything that can be read reactively. `version` changes only when the value does.
///
/// Sources and observers reference each other strongly. The owning `Scope` breaks those cycles on
/// disposal, which avoids weak references (unavailable in Embedded Swift) and unsafe pointers.
class ReactiveSource {
    let runtime: ReactiveRuntime
    private(set) var version: UInt64 = 0
    private(set) var observerEdges: [DependencyEdge] = []
    fileprivate var lastTrackedEvaluation: UInt64 = 0

    init(runtime: ReactiveRuntime) {
        self.runtime = runtime
    }

    /// Brings a derived source up to date. Plain signals are always current.
    func refresh() {}

    final func markChanged() {
        version &+= 1
    }

    final func track() {
        guard let observer = runtime.currentObserver else { return }
        observer.recordDependency(on: self)
    }

    fileprivate final func link(_ observer: ReactiveObserver) -> DependencyEdge {
        let edge = DependencyEdge(source: self, observer: observer, indexInSource: observerEdges.count)
        observerEdges.append(edge)
        return edge
    }

    fileprivate final func unlink(_ edge: DependencyEdge) {
        let last = observerEdges.removeLast()
        guard last !== edge else { return }
        observerEdges[edge.indexInSource] = last
        last.indexInSource = edge.indexInSource
    }
}

/// The dependency bookkeeping shared by computed values and effects.
final class ReactiveObserver {
    private var edges: [DependencyEdge] = []
    private var cursor = 0
    private var evaluationID: UInt64 = 0
    fileprivate(set) var isStale = true
    private(set) var isEvaluating = false

    /// The computed value fed by this observer; `nil` for effects. Cleared on disposal.
    private(set) var derivedSource: ReactiveSource?
    /// The effect to schedule when stale; `nil` for computed values. Cleared on disposal.
    private(set) var effect: Effect?

    func attach(derivedSource: ReactiveSource) {
        self.derivedSource = derivedSource
    }

    func attach(effect: Effect) {
        self.effect = effect
    }

    /// Runs `body` while recording every source it reads, then drops dependencies it no longer reads.
    func evaluate<Result>(in runtime: ReactiveRuntime, _ body: () -> Result) -> Result {
        isEvaluating = true
        isStale = false
        cursor = 0
        evaluationID = runtime.makeEvaluationID()
        runtime.evaluationDepth += 1
        let previous = runtime.currentObserver
        runtime.currentObserver = self
        defer {
            runtime.currentObserver = previous
            runtime.evaluationDepth -= 1
            removeEdges(from: cursor)
            isEvaluating = false
        }
        return body()
    }

    fileprivate func recordDependency(on source: ReactiveSource) {
        guard source.lastTrackedEvaluation != evaluationID else { return }
        source.lastTrackedEvaluation = evaluationID
        if cursor < edges.count, edges[cursor].source === source {
            edges[cursor].seenVersion = source.version
        } else {
            removeEdges(from: cursor)
            edges.append(source.link(self))
        }
        cursor += 1
    }

    /// Whether a dependency really changed, as opposed to possibly having changed.
    func hasChangedDependency() -> Bool {
        for edge in edges {
            edge.source.refresh()
            if edge.source.version != edge.seenVersion { return true }
        }
        return false
    }

    func markCurrent() {
        isStale = false
    }

    func dispose() {
        removeEdges(from: 0)
        cursor = 0
        derivedSource = nil
        effect = nil
    }

    private func removeEdges(from start: Int) {
        while edges.count > start {
            let edge = edges.removeLast()
            edge.source.unlink(edge)
        }
    }
}

extension ReactiveSource {
    /// Marks everything downstream as possibly stale and schedules affected effects.
    /// Iterative, so deep graphs do not exhaust the small WebAssembly stack while being invalidated.
    final func invalidateObservers() {
        var remaining: [ReactiveSource] = [self]
        while let source = remaining.popLast() {
            for edge in source.observerEdges where !edge.observer.isStale {
                edge.observer.isStale = true
                if let derived = edge.observer.derivedSource { remaining.append(derived) }
                if let effect = edge.observer.effect { runtime.schedule(effect) }
            }
        }
    }
}
