/// A value that can be stored as JSON and read back, on every platform including Embedded Swift.
///
/// Structures usually conform through `ModelObject`, which handles one field at a time.
public protocol Model {
    init(json: JSONValue) throws(JSONError)
    var json: JSONValue { get }
}

/// A model with named fields. Read and write each field once, with the same name. PUBLIC_API.md has an example.
public protocol ModelObject: Model {
    init(from object: JSONObject) throws(JSONError)
    func write(to object: inout JSONObject)
}

extension ModelObject {
    public init(json: JSONValue) throws(JSONError) {
        guard case .object(let object) = json else { throw .wrongType(field: "") }
        try self.init(from: object)
    }

    public var json: JSONValue {
        var object = JSONObject()
        write(to: &object)
        return .object(object)
    }
}

extension JSONObject {
    /// Reads a required field. Unknown fields are ignored, so that a newer server can still talk to an older client.
    public func read<Value: Model>(_ name: String) throws(JSONError) -> Value {
        guard let value = value(for: name) else { throw .missingField(name) }
        return try decode(value, as: name)
    }

    /// Reads an optional field. A missing field and `null` both give `nil`.
    public func read<Value: Model>(_ name: String) throws(JSONError) -> Value? {
        guard let value = value(for: name), value != .null else { return nil }
        return try decode(value, as: name)
    }

    public mutating func write<Value: Model>(_ value: Value, as name: String) {
        set(value.json, for: name)
    }

    /// Leaves the field out when there is no value.
    public mutating func write<Value: Model>(_ value: Value?, as name: String) {
        if let value { set(value.json, for: name) }
    }

    /// Adds the field name to errors, so that a nested failure reads like `author.name`.
    private func decode<Value: Model>(_ value: JSONValue, as name: String) throws(JSONError) -> Value {
        do {
            return try Value(json: value)
        } catch {
            switch error {
            case .missingField(let inner): throw .missingField("\(name).\(inner)")
            case .wrongType(let inner): throw .wrongType(field: inner.isEmpty ? name : "\(name).\(inner)")
            case .invalidSyntax, .tooDeep: throw error
            }
        }
    }
}

// MARK: Standard types

extension Bool: Model {
    public init(json: JSONValue) throws(JSONError) {
        guard case .bool(let value) = json else { throw .wrongType(field: "") }
        self = value
    }

    public var json: JSONValue { .bool(self) }
}

extension String: Model {
    public init(json: JSONValue) throws(JSONError) {
        guard case .string(let value) = json else { throw .wrongType(field: "") }
        self = value
    }

    public var json: JSONValue { .string(self) }
}

/// Browsers have a 32-bit `Int`. A number that does not fit is an error, never a wrong value.
extension Int: Model {
    public init(json: JSONValue) throws(JSONError) {
        guard case .integer(let number) = json, let value = Int(exactly: number) else {
            throw .wrongType(field: "")
        }
        self = value
    }

    public var json: JSONValue { .integer(Int64(self)) }
}

extension Int64: Model {
    public init(json: JSONValue) throws(JSONError) {
        guard case .integer(let value) = json else { throw .wrongType(field: "") }
        self = value
    }

    public var json: JSONValue { .integer(self) }
}

extension Double: Model {
    public init(json: JSONValue) throws(JSONError) {
        switch json {
        case .double(let value): self = value
        case .integer(let value): self = Double(value)
        default: throw .wrongType(field: "")
        }
    }

    /// JSON has no infinity and no "not a number". Both become `null`.
    public var json: JSONValue { isFinite ? .double(self) : .null }
}

extension Array: Model where Element: Model {
    public init(json: JSONValue) throws(JSONError) {
        guard case .array(let values) = json else { throw .wrongType(field: "") }
        var elements: [Element] = []
        elements.reserveCapacity(values.count)
        for value in values { elements.append(try Element(json: value)) }
        self = elements
    }

    public var json: JSONValue { .array(map { $0.json }) }
}
