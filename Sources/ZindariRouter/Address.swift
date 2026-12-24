/// The place of a page inside an application: a list of texts, shown as a path such as `/orders/42`.
///
/// Any text is a valid segment. Text that has a meaning in paths is escaped, so an address made from untrusted text
/// never leads to another page, host or program.
public struct Address: Hashable, Sendable {
    public let segments: [String]

    public init(segments: [String]) {
        self.segments = segments
    }

    /// Reads a path that starts with a slash. Ignores a query and a fragment. Returns `nil` for an empty segment, which
    /// includes a slash at the end, for `.` and `..`, and for invalid escapes.
    public init?(parsing path: String) {
        let bytes = Array(path.utf8.prefix { $0 != UInt8(ascii: "?") && $0 != UInt8(ascii: "#") })
        guard bytes.first == UInt8(ascii: "/") else { return nil }
        var segments: [String] = []
        if bytes.count > 1 {
            for part in bytes.dropFirst().split(
                separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
            {
                guard let segment = Self.decode(part) else { return nil }
                segments.append(segment)
            }
        }
        self.segments = segments
    }

    public var path: String {
        segments.isEmpty ? "/" : segments.map { "/" + Self.encode($0) }.joined()
    }

    private static func encode(_ segment: String) -> String {
        let digits = Array("0123456789ABCDEF".utf8)
        var bytes: [UInt8] = []
        for byte in (needsMark(segment) ? "~" + segment : segment).utf8 {
            if isPlain(byte) {
                bytes.append(byte)
            } else {
                bytes += [UInt8(ascii: "%"), digits[Int(byte >> 4)], digits[Int(byte & 15)]]
            }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func decode(_ part: ArraySlice<UInt8>) -> String? {
        var bytes: [UInt8] = []
        var rest = part
        while let byte = rest.popFirst() {
            guard byte == UInt8(ascii: "%") else {
                bytes.append(byte)
                continue
            }
            guard let high = rest.popFirst().flatMap(hexadecimalValue),
                let low = rest.popFirst().flatMap(hexadecimalValue)
            else { return nil }
            bytes.append(high << 4 | low)
        }
        let text = String(decoding: bytes, as: UTF8.self)
        guard text.utf8.elementsEqual(bytes) else { return nil }
        guard needsMark(text) else { return text }
        return text.first == "~" ? String(text.dropFirst()) : nil
    }

    /// Browsers drop empty segments, `.` and `..`, even when they are escaped. Such text gets a `~` in front, and so does
    /// text that already looks marked, which keeps every address reversible.
    private static func needsMark(_ segment: String) -> Bool {
        let rest = segment.utf8.drop { $0 == UInt8(ascii: "~") }
        return rest.count <= 2 && rest.allSatisfy { $0 == UInt8(ascii: ".") }
    }

    private static func isPlain(_ byte: UInt8) -> Bool {
        switch Unicode.Scalar(byte) {
        case "a"..."z", "A"..."Z", "0"..."9", "-", ".", "_", "~": true
        default: false
        }
    }

    private static func hexadecimalValue(_ byte: UInt8) -> UInt8? {
        switch Unicode.Scalar(byte) {
        case "0"..."9": byte - UInt8(ascii: "0")
        case "a"..."f": byte - UInt8(ascii: "a") + 10
        case "A"..."F": byte - UInt8(ascii: "A") + 10
        default: nil
        }
    }
}
