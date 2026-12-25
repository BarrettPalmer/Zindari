/// The content of a request as it arrives. Read it once, either in parts or with `collect(upTo:)`.
public struct RequestBody: AsyncSequence, Sendable {
    public struct AsyncIterator: AsyncIteratorProtocol {
        fileprivate let readNext: () async throws -> [UInt8]?

        public mutating func next() async throws -> [UInt8]? {
            try await readNext()
        }
    }

    private let makeReader: @Sendable () -> () async throws -> [UInt8]?

    public init(_ bytes: [UInt8]) {
        makeReader = {
            var rest: [UInt8]? = bytes.isEmpty ? nil : bytes
            return {
                defer { rest = nil }
                return rest
            }
        }
    }

    /// For adapters: passes on content that is still arriving.
    public init<Parts: AsyncSequence & Sendable>(_ parts: Parts)
    where Parts.Element == [UInt8], Parts.AsyncIterator: SendableMetatype {
        makeReader = {
            var iterator = parts.makeAsyncIterator()
            return { try await iterator.next() }
        }
    }

    public func makeAsyncIterator() -> AsyncIterator {
        AsyncIterator(readNext: makeReader())
    }

    /// The whole content. Stops reading and fails with status 413 when it is larger than `limit` bytes.
    public func collect(upTo limit: Int) async throws -> [UInt8] {
        var bytes: [UInt8] = []
        for try await part in self {
            guard part.count <= limit - bytes.count else {
                throw RequestError(.contentTooLarge, "The request is larger than \(limit) bytes")
            }
            bytes += part
        }
        // A cancelled sequence just ends. Its content would look complete.
        try Task.checkCancellation()
        return bytes
    }
}
