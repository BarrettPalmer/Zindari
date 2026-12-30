/// The pattern of a route, read with the rules of `Route` in ZindariRouter.
struct AddressPattern {
    enum Part: Equatable {
        case fixed(String)
        case value(name: String)
    }

    struct Invalid: Error {
        let reason: String
    }

    let text: String
    let parts: [Part]

    var valueNames: [String] {
        parts.compactMap { part in
            if case .value(let name) = part { name } else { nil }
        }
    }

    init(_ text: String) throws(Invalid) {
        self.text = text
        guard text.first == "/" else { throw Invalid(reason: "must start with a slash") }
        var parts: [Part] = []
        if text != "/" {
            for part in text.dropFirst().split(separator: "/", omittingEmptySubsequences: false) {
                parts.append(try Self.parse(part))
            }
        }
        self.parts = parts
        guard Set(valueNames).count == valueNames.count else {
            throw Invalid(reason: "has two values with the same name")
        }
    }

    private static func parse(_ part: Substring) throws(Invalid) -> Part {
        if part.count > 2, part.first == "{", part.last == "}" {
            let name = part.dropFirst().dropLast()
            guard name.first?.isNumber == false, name.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" })
            else { throw Invalid(reason: "has the value {\(name)}, which cannot be the name of a property") }
            return .value(name: String(name))
        }
        guard !part.isEmpty, !part.contains(where: { $0 == "{" || $0 == "}" }) else {
            throw Invalid(reason: "has an empty or incomplete part")
        }
        return .fixed(String(part))
    }

    /// Whether both accept addresses of the same form. The names of values make no difference.
    func hasSameForm(as other: AddressPattern) -> Bool {
        !precedes(other) && !other.precedes(self)
    }

    /// Defines which page comes first: at the first part that differs, fixed text comes before a value. Short patterns
    /// precede long ones and fixed text is in alphabetical order, only to have one order for every set of pages.
    func precedes(_ other: AddressPattern) -> Bool {
        guard parts.count == other.parts.count else { return parts.count < other.parts.count }
        for pair in zip(parts, other.parts) {
            switch pair {
            case (.fixed(let text), .fixed(let otherText)):
                if text != otherText { return text < otherText }
            case (.fixed, .value): return true
            case (.value, .fixed): return false
            case (.value, .value): continue
            }
        }
        return false
    }
}
