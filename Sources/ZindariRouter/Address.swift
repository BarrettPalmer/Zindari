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
        var bytes: [UInt8] = []
        for segment in segments {
            bytes.append(UInt8(ascii: "/"))
            if Self.needsMark(segment) { bytes.append(UInt8(ascii: "~")) }
            for byte in segment.utf8 { Self.encode(byte, into: &bytes) }
        }
        return bytes.isEmpty ? "/" : String(decoding: bytes, as: UTF8.self)
    }

    private static func encode(_ byte: UInt8, into bytes: inout [UInt8]) {
        guard !isPlain(byte) else { return bytes.append(byte) }
        bytes.append(UInt8(ascii: "%"))
        for digit in [byte >> 4, byte & 15] {
            bytes.append(digit < 10 ? UInt8(ascii: "0") + digit : UInt8(ascii: "A") + digit - 10)
        }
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
        return bytes.first == UInt8(ascii: "~") ? String(decoding: bytes.dropFirst(), as: UTF8.self) : nil
    }

    /// Browsers drop empty segments, `.` and `..`, even when they are escaped. Such text gets a `~` in front, and so does
    /// text that already looks marked, which keeps every address reversible.
    private static func needsMark(_ segment: String) -> Bool {
        var dots = 0
        for byte in segment.utf8 {
            if byte == UInt8(ascii: ".") {
                dots += 1
            } else if byte != UInt8(ascii: "~") || dots > 0 {
                return false
            }
        }
        return dots <= 2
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
