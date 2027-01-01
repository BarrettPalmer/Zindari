/// An IPv4 or IPv6 address. An IPv4 address is kept in its IPv6 form, `::ffff:a.b.c.d`, so both ways to write it are equal.
struct IPAddress: Hashable, Sendable {
    let high: UInt64
    let low: UInt64

    private var isIPv4: Bool { high == 0 && low >> 32 == 0xFFFF }

    /// What counts as one client. A person usually has a whole IPv6 network of 64 bits, and can use any address in it.
    var client: IPAddress { isIPv4 ? self : IPAddress(high: high, low: 0) }

    private init(high: UInt64, low: UInt64) {
        self.high = high
        self.low = low
    }

    /// `nil` if the text is anything but one address: a name, a port, brackets or a zone make it `nil` too.
    init?(_ text: some StringProtocol) {
        let bytes = Array(text.utf8)
        guard bytes.contains(UInt8(ascii: ":")) else {
            guard let value = Self.readIPv4(bytes[...]) else { return nil }
            self.init(high: 0, low: 0xFFFF << 32 | UInt64(value))
            return
        }
        guard let groups = Self.readIPv6(bytes[...]) else { return nil }
        let join = { (part: ArraySlice<UInt16>) in part.reduce(UInt64(0)) { $0 << 16 | UInt64($1) } }
        self.init(high: join(groups[..<4]), low: join(groups[4...]))
    }

    private static func readIPv4(_ text: ArraySlice<UInt8>) -> UInt32? {
        let parts = text.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var value: UInt32 = 0
        for part in parts {
            // Some programs read a leading zero as the start of an octal number.
            guard 1...3 ~= part.count, part.count == 1 || part.first != UInt8(ascii: "0"),
                part.allSatisfy({ 48...57 ~= $0 }), let byte = UInt8(String(decoding: part, as: UTF8.self))
            else { return nil }
            value = value << 8 | UInt32(byte)
        }
        return value
    }

    /// The eight groups. `::` stands for one or more groups of zeros and appears at most once.
    private static func readIPv6(_ text: ArraySlice<UInt8>) -> [UInt16]? {
        let colon = UInt8(ascii: ":")
        let gap = text.indices.dropLast().first { text[$0] == colon && text[$0 + 1] == colon }
        guard let gap else {
            guard let groups = readGroups(text, mayEndInIPv4: true), groups.count == 8 else { return nil }
            return groups
        }
        guard let before = readGroups(text[..<gap], mayEndInIPv4: false),
            let after = readGroups(text[(gap + 2)...], mayEndInIPv4: true), before.count + after.count < 8
        else { return nil }
        return before + Array(repeating: 0, count: 8 - before.count - after.count) + after
    }

    private static func readGroups(_ text: ArraySlice<UInt8>, mayEndInIPv4: Bool) -> [UInt16]? {
        guard !text.isEmpty else { return [] }
        let parts = text.split(separator: UInt8(ascii: ":"), omittingEmptySubsequences: false)
        var groups: [UInt16] = []
        for (number, part) in parts.enumerated() {
            if mayEndInIPv4, number == parts.count - 1, let value = readIPv4(part) {
                groups += [UInt16(value >> 16), UInt16(truncatingIfNeeded: value)]
                continue
            }
            // The number parser would also accept a sign.
            guard 1...4 ~= part.count, part.first != UInt8(ascii: "+"),
                let group = UInt16(String(decoding: part, as: UTF8.self), radix: 16)
            else { return nil }
            groups.append(group)
        }
        return groups
    }
}
