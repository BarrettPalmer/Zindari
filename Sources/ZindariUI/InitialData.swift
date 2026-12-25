/// The data that the server sent together with a page. Only the first page may use it: when the user returns to that page
/// later, the data is old.
public final class InitialData<Content> {
    private var content: Content?

    public init(_ content: Content) {
        self.content = content
    }

    /// Returns the data the first time, and `nil` after that. Pages load their data themselves if they get `nil`.
    public func take() -> Content? {
        defer { content = nil }
        return content
    }
}
