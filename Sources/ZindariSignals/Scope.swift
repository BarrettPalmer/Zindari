/// Owns computed values, effects, cleanups and child scopes, and disposes them together.
///
/// Whoever creates a root scope must call `dispose()` when finished with it. Nodes reference each other
/// strongly, so a root that is dropped without disposal leaks its graph.
public final class Scope {
    public let runtime: ReactiveRuntime
    public private(set) var isDisposed = false
    private var parent: Scope?
    private var keyInParent = 0
    private var children: [Int: Scope] = [:]
    private var lastChildKey = 0
    private var disposals: [() -> Void] = []
    private var errorHandler: ((any Error) -> Void)?

    public init(runtime: ReactiveRuntime = ReactiveRuntime()) {
        self.runtime = runtime
    }

    // MARK: Creating reactive values

    public func signal<Value: Equatable>(_ value: Value) -> Signal<Value> {
        signal(value, isEqual: ==)
    }

    /// Use this form for values that are not `Equatable`, or that need cheaper change detection.
    public func signal<Value>(_ value: Value, isEqual: @escaping (Value, Value) -> Bool) -> Signal<Value> {
        Signal(value, runtime: runtime, isEqual: isEqual)
    }

    public func computed<Value: Equatable>(_ compute: @escaping () -> Value) -> Computed<Value> {
        computed(isEqual: ==, compute)
    }

    public func computed<Value>(
        isEqual: @escaping (Value, Value) -> Bool,
        _ compute: @escaping () -> Value
    ) -> Computed<Value> {
        let computed = Computed(runtime: runtime, isEqual: isEqual, compute: compute)
        onCleanup(computed.dispose)
        return computed
    }

    /// Runs `body` now, and again whenever a reactive value it read has changed.
    public func effect(_ body: @escaping () throws -> Void) {
        start(.plain(body))
    }

    /// An effect whose body receives a scope that lives until the next run. Use it for cleanups and
    /// nested effects.
    public func scopedEffect(_ body: @escaping (Scope) throws -> Void) {
        start(.scoped(body))
    }

    private func start(_ body: Effect.Body) {
        guard !isDisposed else { return }
        let effect = Effect(owner: self, body: body)
        disposals.append(effect.dispose)
        effect.run()
        runtime.flushIfIdle()
    }

    // MARK: Lifecycle

    /// Creates a scope that is disposed with this one, or earlier. A disposed scope has disposed children.
    public func makeChild() -> Scope {
        let child = Scope(runtime: runtime)
        guard !isDisposed else {
            child.isDisposed = true
            return child
        }
        lastChildKey += 1
        child.parent = self
        child.keyInParent = lastChildKey
        children[lastChildKey] = child
        return child
    }

    /// Runs `cleanup` on disposal, or immediately if the scope is already disposed.
    public func onCleanup(_ cleanup: @escaping () -> Void) {
        guard !isDisposed else { return cleanup() }
        disposals.append(cleanup)
    }

    /// Disposes children, then this scope's own contents, each in reverse creation order.
    public func dispose() {
        guard !isDisposed else { return }
        isDisposed = true
        for key in children.keys.sorted(by: >) { children[key]?.dispose() }
        children.removeAll()
        let pending = disposals
        disposals.removeAll()
        runtime.untracked {
            for dispose in pending.reversed() { dispose() }
        }
        parent?.children[keyInParent] = nil
        parent = nil
        errorHandler = nil
    }

    // MARK: Errors

    /// Handles errors thrown by effects in this scope and in descendants without their own handler.
    public func onError(_ handler: @escaping (any Error) -> Void) {
        errorHandler = handler
    }

    func handle(_ error: any Error) {
        var scope: Scope? = self
        while let current = scope {
            if let handler = current.errorHandler { return handler(error) }
            scope = current.parent
        }
        runtime.fail("an effect failed and no enclosing scope has an onError handler")
    }
}
