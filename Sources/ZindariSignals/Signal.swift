/// A mutable reactive value. Create one with `Scope.signal(_:)`.
public final class Signal<Value> {
    private let source: ReactiveSource
    private let isEqual: (Value, Value) -> Bool
    private var storage: Value

    init(_ value: Value, runtime: ReactiveRuntime, isEqual: @escaping (Value, Value) -> Bool) {
        self.source = ReactiveSource(runtime: runtime)
        self.storage = value
        self.isEqual = isEqual
    }

    /// Reading subscribes the running computed value or effect. Writing an equal value does nothing.
    public var value: Value {
        get {
            source.runtime.metrics.signalReads += 1
            source.track()
            return storage
        }
        set {
            let runtime = source.runtime
            guard !runtime.isEvaluatingComputed else {
                runtime.fail("a computed value must not write to a signal")
            }
            runtime.metrics.signalWrites += 1
            guard !isEqual(storage, newValue) else { return }
            storage = newValue
            source.markChanged()
            source.invalidateObservers()
            runtime.flushIfIdle()
        }
    }

    /// Reads the value without subscribing.
    public func peek() -> Value {
        storage
    }
}
