/// Errors raised by the reactive engine itself.
public enum ReactiveError: Error, Equatable {
    /// Effects kept triggering each other past the flush limit.
    case runawayEffects(limit: Int)
}

/// Counts of the work performed by a runtime.
public struct ReactiveMetrics: Equatable, Sendable {
    public var signalReads = 0
    public var signalWrites = 0
    public var computedEvaluations = 0
    public var effectExecutions = 0

    public init() {}
}

/// Scheduling and tracking state for one reactive graph.
///
/// Deliberately neither global nor `Sendable`: the compiler then keeps each graph inside a single
/// concurrency domain, and independent graphs (for example one per server request) share nothing.
public final class ReactiveRuntime {
    static let maximumFlushPasses = 100

    public internal(set) var metrics = ReactiveMetrics()
    /// Receives the message of a programming error just before the program stops. Browsers do not show such
    /// messages by themselves.
    public var onFailure: ((String) -> Void)?
    var currentObserver: ReactiveObserver?
    var evaluationDepth = 0
    var computedDepth = 0

    private var pendingEffects: [Effect] = []
    private var batchDepth = 0
    private var isFlushing = false
    private var lastEffectID: UInt64 = 0
    private var lastEvaluationID: UInt64 = 0

    public init() {}

    public func resetMetrics() {
        metrics = ReactiveMetrics()
    }

    /// Defers effects until the outermost batch ends. Values read inside a batch are already current.
    public func batch<Result>(_ body: () throws -> Result) rethrows -> Result {
        batchDepth += 1
        defer {
            batchDepth -= 1
            flushIfIdle()
        }
        return try body()
    }

    /// Runs `body` without recording dependencies.
    public func untracked<Result>(_ body: () throws -> Result) rethrows -> Result {
        let previous = currentObserver
        currentObserver = nil
        defer { currentObserver = previous }
        return try body()
    }

    /// Reports a programming error, then stops the program.
    public func fail(_ message: String) -> Never {
        onFailure?(message)
        fatalError("Zindari: \(message)")
    }

    var isEvaluatingComputed: Bool { computedDepth > 0 }

    func makeEffectID() -> UInt64 {
        lastEffectID += 1
        return lastEffectID
    }

    func makeEvaluationID() -> UInt64 {
        lastEvaluationID += 1
        return lastEvaluationID
    }

    func schedule(_ effect: Effect) {
        pendingEffects.append(effect)
    }

    func flushIfIdle() {
        guard batchDepth == 0, evaluationDepth == 0, !isFlushing else { return }
        isFlushing = true
        defer { isFlushing = false }
        var passes = 0
        while !pendingEffects.isEmpty {
            guard passes < Self.maximumFlushPasses else { return abandonRunawayEffects() }
            passes += 1
            runPendingPass()
        }
    }

    private func runPendingPass() {
        var effects = pendingEffects
        pendingEffects.removeAll(keepingCapacity: true)
        effects.sort { $0.id < $1.id }
        for effect in effects { effect.runIfNeeded() }
    }

    private func abandonRunawayEffects() {
        let abandoned = pendingEffects
        pendingEffects.removeAll()
        let error = ReactiveError.runawayEffects(limit: Self.maximumFlushPasses)
        for effect in abandoned { effect.abandon(with: error) }
    }
}
