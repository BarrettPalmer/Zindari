/// Collects values from closures that run concurrently.
struct Recorder<Value: Sendable>: Sendable {
    private let stream: AsyncStream<Value>
    private let continuation: AsyncStream<Value>.Continuation

    init() {
        (stream, continuation) = AsyncStream.makeStream()
    }

    func add(_ value: Value) {
        continuation.yield(value)
    }

    /// Ends the recording. Call it once, after the last value.
    func finish() async -> [Value] {
        continuation.finish()
        var values: [Value] = []
        for await value in stream { values.append(value) }
        return values
    }
}
