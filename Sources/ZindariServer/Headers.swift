/// The header fields of a request or a response, in order. Names are stored in lower case.
///
/// Control characters in a value become spaces, so untrusted text cannot add another header.
public struct Headers: Equatable, Sendable {
    public private(set) var fields: [HeaderField] = []

    public init() {}

    /// The first value with this name. Setting it replaces every value with this name; `nil` removes them.
    public subscript(name: String) -> String? {
        get {
            let name = name.lowercased()
            return fields.first { $0.name == name }?.value
        }
        set {
            let lowercase = name.lowercased()
            fields.removeAll { $0.name == lowercase }
            if let newValue { add(newValue, for: name) }
        }
    }

    /// Adds a value and keeps existing ones, which `set-cookie` needs. The name must be a valid header name.
    public mutating func add(_ value: String, for name: String) {
        guard !name.isEmpty, name.utf8.allSatisfy(Self.isAllowedInName) else {
            fatalError("Zindari: \(name) is not a valid header name")
        }
        let isControl = { (scalar: Unicode.Scalar) in
            scalar.value < 0x20 && scalar != "\t" || scalar.value == 0x7F
        }
        var safeValue = ""
        for scalar in value.unicodeScalars {
            safeValue.unicodeScalars.append(isControl(scalar) ? " " : scalar)
        }
        fields.append(HeaderField(name: name.lowercased(), value: safeValue))
    }

    private static func isAllowedInName(_ byte: UInt8) -> Bool {
        switch Unicode.Scalar(byte) {
        case "a"..."z", "A"..."Z", "0"..."9", "!", "#", "$", "%", "&", "'", "*", "+", "-", ".", "^", "_", "`",
            "|", "~":
            true
        default: false
        }
    }
}

public struct HeaderField: Equatable, Sendable {
    public let name: String
    public let value: String
}
