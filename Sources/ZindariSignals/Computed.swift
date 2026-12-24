/// A lazily evaluated, cached value derived from other reactive values.
/// Create one with `Scope.computed(_:)`.
public final class Computed<Value> {
    private let source: ComputedSource<Value>

    init(
        runtime: ReactiveRuntime,
        isEqual: @escaping (Value, Value) -> Bool,
        compute: @escaping () -> Value
    ) {
        source = ComputedSource(runtime: runtime, isEqual: isEqual, compute: compute)
    }

    /// Reading subscribes the running computed value or effect.
    public var value: Value {
        let value = source.currentValue()
        source.track()
        return value
    }

    /// Reads the value without subscribing.
    public func peek() -> Value {
        source.currentValue()
    }

    func dispose() {
        source.dispose()
    }
}

private final class ComputedSource<Value>: ReactiveSource {
    private let observer = ReactiveObserver()
    private let isEqual: (Value, Value) -> Bool
    private let compute: () -> Value
    private var cached: Value?
    private var isDisposed = false

    init(
        runtime: ReactiveRuntime,
        isEqual: @escaping (Value, Value) -> Bool,
        compute: @escaping () -> Value
    ) {
        self.isEqual = isEqual
        self.compute = compute
        super.init(runtime: runtime)
        observer.attach(derivedSource: self)
    }

    func currentValue() -> Value {
        // A disposed node has no subscriptions, so its cache could silently go stale.
        guard !isDisposed else { return runtime.untracked(compute) }
        refresh()
        guard let cached else { preconditionFailure("Zindari: computed value missing after refresh") }
        return cached
    }

    override func refresh() {
        guard !isDisposed else { return }
        guard !observer.isEvaluating else { runtime.fail("circular dependency between computed values") }
        guard observer.isStale else { return }
        if cached != nil, !observer.hasChangedDependency() {
            observer.markCurrent()
            return
        }
        store(evaluate())
    }

    func dispose() {
        isDisposed = true
        cached = nil
        observer.dispose()
    }

    private func evaluate() -> Value {
        runtime.metrics.computedEvaluations += 1
        runtime.computedDepth += 1
        defer { runtime.computedDepth -= 1 }
        return observer.evaluate(in: runtime, compute)
    }

    private func store(_ value: Value) {
        if let cached, isEqual(cached, value) { return }
        cached = value
        markChanged()
    }
}
