/// One file of a website, with its compressed form if it has one. Picks what to answer from the request's header.
struct SiteFile: Sendable {
    private struct Form: Sendable {
        let tag: String
        let response: Response
    }

    private let plain: Form
    private let compressed: Form?

    /// `compressed` is the content as gzip. `headers` apply to both forms.
    init(_ bytes: [UInt8], compressed: [UInt8]?, headers: Headers) {
        func form(_ bytes: [UInt8], suffix: String, encoding: String?) -> Form {
            let tag = "\"\(ContentHash.text(of: bytes))\(suffix)\""
            var response = Response(headers: headers, body: ResponseBody(bytes))
            response.headers["etag"] = tag
            response.headers["content-encoding"] = encoding
            return Form(tag: tag, response: response)
        }
        plain = form(bytes, suffix: "", encoding: nil)
        self.compressed = compressed.map { form($0, suffix: "-gzip", encoding: "gzip") }
    }

    func response(to request: Headers) -> Response {
        let form = compressed.flatMap { Self.acceptsGzip(request) ? $0 : nil } ?? plain
        guard Self.matches(form.tag, request) else { return form.response }
        // A 304 repeats what decides about reuse, and nothing that describes content it does not send.
        var response = Response(status: .notModified)
        for name in ["cache-control", "etag", "vary"] {
            response.headers[name] = form.response.headers[name]
        }
        return response
    }

    /// The parts of every header field with this name, which together form one list.
    private static func list(_ name: String, in headers: Headers) -> [String] {
        headers.fields.filter { $0.name == name }.flatMap { field in
            // Characters would join a comma with a following accent, so the split works on bytes.
            field.value.utf8.split(separator: UInt8(ascii: ",")).map { trimmed($0) }
        }
    }

    private static func trimmed(_ text: Substring.UTF8View) -> String {
        let isSpace = { (byte: UInt8) in byte == UInt8(ascii: " ") || byte == UInt8(ascii: "\t") }
        let start = text.drop(while: isSpace)
        let length = start.reversed().drop(while: isSpace).count
        return String(decoding: start.prefix(length), as: UTF8.self)
    }

    /// A name for gzip counts before `*`. Anything unclear counts as a refusal, because plain content always works.
    private static func acceptsGzip(_ headers: Headers) -> Bool {
        var named: [Bool] = []
        var others: [Bool] = []
        for entry in list("accept-encoding", in: headers) {
            let parts = entry.utf8.split(separator: UInt8(ascii: ";"), omittingEmptySubsequences: false)
                .map { trimmed($0).lowercased() }
            let accepted = parts.count == 1 || parts.count == 2 && isPositiveWeight(parts[1])
            switch parts.first {
            case "gzip", "x-gzip": named.append(accepted)
            case "*": others.append(accepted)
            default: break
            }
        }
        let decisive = named.isEmpty ? others : named
        return !decisive.isEmpty && !decisive.contains(false)
    }

    /// Whether this is `q=` with a value above zero: `0.001` to `1.000`, with at most three decimals.
    private static func isPositiveWeight(_ parameter: String) -> Bool {
        let bytes = Array(parameter.utf8)
        guard bytes.starts(with: "q=".utf8), bytes.count >= 3, bytes.count <= 7 else { return false }
        let whole = bytes[2]
        let fraction = bytes.dropFirst(3)
        if let point = fraction.first, point != UInt8(ascii: ".") { return false }
        let digits = fraction.dropFirst()
        let zero = UInt8(ascii: "0")
        guard digits.allSatisfy({ (zero...UInt8(ascii: "9")).contains($0) }) else { return false }
        if whole == UInt8(ascii: "1") { return digits.allSatisfy { $0 == zero } }
        return whole == zero && digits.contains { $0 != zero }
    }

    /// The weak comparison that `if-none-match` asks for: `W/` in front of a tag makes no difference.
    private static func matches(_ tag: String, _ headers: Headers) -> Bool {
        list("if-none-match", in: headers).contains { entry in
            if entry == "*" { return true }
            let weak = entry.utf8.starts(with: "W/".utf8)
            return entry.utf8.dropFirst(weak ? 2 : 0).elementsEqual(tag.utf8)
        }
    }
}

/// A 128-bit fingerprint of content, written here because neither Foundation nor cryptography is available. Two files of a
/// build share one only by a chance of about 1 in 10^38, but it is easy to construct such files on purpose, so it must
/// never identify content that strangers can choose, and never prove that content is unchanged.
private enum ContentHash {
    static func text(of bytes: [UInt8]) -> String {
        var first: UInt64 = 0xcbf2_9ce4_8422_2325
        var second: UInt64 = 0x9e37_79b9_7f4a_7c15
        for byte in bytes {
            first = (first ^ UInt64(byte)) &* 0x0000_0100_0000_01b3
            second = (second ^ UInt64(byte)) &* 0xc2b2_ae3d_27d4_eb4f
            second = second << 29 | second >> 35
        }
        first ^= UInt64(bytes.count)
        first &+= second
        second &+= first
        return hexadecimal(mixed(first)) + hexadecimal(mixed(second))
    }

    /// Lets every bit of the input change every bit of the result. These are the last steps of SplitMix64.
    private static func mixed(_ value: UInt64) -> UInt64 {
        var value = value
        value = (value ^ value >> 30) &* 0xbf58_476d_1ce4_e5b9
        value = (value ^ value >> 27) &* 0x94d0_49bb_1331_11eb
        return value ^ value >> 31
    }

    private static func hexadecimal(_ value: UInt64) -> String {
        let digits = String(value, radix: 16)
        return String(repeating: "0", count: 16 - digits.count) + digits
    }
}
