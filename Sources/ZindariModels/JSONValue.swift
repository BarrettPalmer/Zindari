/// A JSON document in memory.
public enum JSONValue: Equatable, Sendable {
    case null
    case bool(Bool)
    /// A number written without a fraction or exponent that fits in 64 bits.
    case integer(Int64)
    case double(Double)
    case string(String)
    case array([JSONValue])
    case object(JSONObject)

    /// Reads one complete document. Rejects trailing content, repeated names and invalid UTF-8.
    public init(parsing bytes: [UInt8]) throws(JSONError) {
        var parser = JSONParser(bytes: bytes)
        self = try parser.parseDocument()
    }

    public init(parsing text: String) throws(JSONError) {
        try self.init(parsing: Array(text.utf8))
    }

    /// The document as UTF-8 text without spaces. Fields keep their order, so equal models give equal bytes.
    public var bytes: [UInt8] {
        var writer = JSONWriter()
        writer.write(self)
        return writer.bytes
    }
}

/// The fields of a JSON object, in order.
public struct JSONObject: Equatable, Sendable {
    public struct Field: Equatable, Sendable {
        public let name: String
        public let value: JSONValue
    }

    public private(set) var fields: [Field] = []
    private var positions: [String: Int] = [:]

    public init() {}

    public func value(for name: String) -> JSONValue? {
        positions[name].map { fields[$0].value }
    }

    /// Adds a field, or replaces the value of the field with this name.
    public mutating func set(_ value: JSONValue, for name: String) {
        let field = Field(name: name, value: value)
        if let position = positions[name] {
            fields[position] = field
        } else {
            positions[name] = fields.count
            fields.append(field)
        }
    }
}
