/// A side effect that reruns after its dependencies change. Owned and disposed by a `Scope`.
final class Effect {
    enum Body {
        case plain(() throws -> Void)
        /// Receives a scope that lives until the next run. Creating it costs time, so only effects that ask get one.
        case scoped((Scope) throws -> Void)
    }

    /// Creation order. Effects in one flush pass run in this order, so owners run before what they own.
    let id: UInt64
    private let observer = ReactiveObserver()
    private let runtime: ReactiveRuntime
    private let body: Body
    /// Cleared on disposal, which breaks the ownership cycle.
    private var owner: Scope?
    private var runScope: Scope?

    init(owner: Scope, body: Body) {
        self.owner = owner
        self.runtime = owner.runtime
        self.body = body
        id = owner.runtime.makeEffectID()
        observer.attach(effect: self)
    }

    func runIfNeeded() {
        guard owner != nil, observer.isStale else { return }
        if observer.hasChangedDependency() {
            run()
        } else {
            observer.markCurrent()
        }
    }

    /// Disposes everything created by the previous run, then runs the body again.
    func run() {
        guard let owner else { return }
        runScope?.dispose()
        runtime.metrics.effectExecutions += 1
        let failure = observer.evaluate(in: runtime) { failureOfBody(ownedBy: owner) }
        // The body may have disposed this effect while it was still recording dependencies.
        if self.owner == nil { observer.dispose() }
        if let failure { owner.handle(failure) }
    }

    /// Stops the current flush from rerunning this effect. A later change can still trigger it.
    func abandon(with error: ReactiveError) {
        observer.markCurrent()
        owner?.handle(error)
    }

    func dispose() {
        observer.dispose()
        owner = nil
        runScope = nil
    }

    private func failureOfBody(ownedBy owner: Scope) -> (any Error)? {
        do {
            switch body {
            case .plain(let run):
                try run()
            case .scoped(let run):
                let scope = owner.makeChild()
                runScope = scope
                try run(scope)
            }
            return nil
        } catch {
            return error
        }
    }
}
