/// An address that is safe to put into the header of a message and into a log. It says nothing about whether the
/// mailbox exists.
///
/// Surrounding spaces are removed and letters become lower case, so one mailbox is one user. Send messages to `text`, never
/// to what somebody typed: otherwise a code for one address could reach another one.
public struct EmailAddress: Hashable, Sendable, CustomStringConvertible {
    public let text: String
    public var description: String { text }

    /// `nil` for everything but the common form `name@example.com`. Quoted names, comments, addresses of computers and
    /// letters outside ASCII are refused. Letters that only look alike can therefore never belong to different users.
    public init?(_ input: String) {
        // Checked before changing the case, because some other letters become ASCII then.
        guard input.utf8.count <= 1000, input.utf8.allSatisfy({ $0 < 0x80 }) else { return nil }
        let withoutStart = input.drop(while: \.isWhitespace)
        let end = withoutStart.lastIndex { !$0.isWhitespace }.map { withoutStart.index(after: $0) }
        let text = withoutStart[..<(end ?? withoutStart.startIndex)].lowercased()
        let parts = text.utf8.split(separator: UInt8(ascii: "@"), omittingEmptySubsequences: false)
        guard text.utf8.count <= 254, parts.count == 2, Self.isName(parts[0]), Self.isDomain(parts[1]) else {
            return nil
        }
        self.text = text
    }

    private static func isName(_ name: Substring.UTF8View) -> Bool {
        // Programs that send email could take a leading hyphen for an option.
        guard name.count <= 64, name.first != UInt8(ascii: "-") else { return false }
        return name.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false).allSatisfy { part in
            !part.isEmpty
                && part.allSatisfy { isLetterOrDigit($0) || "!#$%&'*+-/=?^_`{|}~".utf8.contains($0) }
        }
    }

    private static func isDomain(_ domain: Substring.UTF8View) -> Bool {
        let hyphen = UInt8(ascii: "-")
        let labels = domain.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        guard labels.count >= 2, let last = labels.last, !last.allSatisfy(isDigit) else { return false }
        return labels.allSatisfy { label in
            (1...63).contains(label.count) && label.first != hyphen && label.last != hyphen
                && label.allSatisfy { isLetterOrDigit($0) || $0 == hyphen }
        }
    }

    private static func isDigit(_ byte: UInt8) -> Bool {
        (UInt8(ascii: "0")...UInt8(ascii: "9")).contains(byte)
    }

    private static func isLetterOrDigit(_ byte: UInt8) -> Bool {
        isDigit(byte) || (UInt8(ascii: "a")...UInt8(ascii: "z")).contains(byte)
    }
}
