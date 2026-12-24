/// Why text could not be read as JSON, or JSON could not be read as a model.
public enum JSONError: Error, Equatable, Sendable {
    /// The text is not valid JSON. `offset` counts bytes from the start.
    case invalidSyntax(offset: Int)
    /// Arrays and objects are nested deeper than the limit, which protects against hostile input.
    case tooDeep(limit: Int)
    case missingField(String)
    case wrongType(field: String)
}
