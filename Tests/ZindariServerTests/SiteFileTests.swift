import Testing
import ZindariRouter
import ZindariServer

private let text = Array("plain content".utf8)
private let packed: [UInt8] = [0x1f, 0x8b, 1, 2, 3]

private let application = ServerApplication(
    [],
    files: SiteFiles([
        "index.html": text, "index.html.gz": packed, "small.txt": text, "archive.tar.gz": packed,
        "other.wasm": Array("plain contenu".utf8),
    ]),
    onError: { error, _ in Issue.record(error) })

private func get(_ target: String, _ fields: [(String, String)] = [], method: Method = .get) async -> Response
{
    var headers = Headers()
    for (name, value) in fields { headers.add(value, for: name) }
    return await application.respond(to: Request(method, target, headers: headers))
}

private func tag(of target: String, accepting encoding: String = "") async throws -> String {
    try #require(await get(target, [("accept-encoding", encoding)]).headers["etag"])
}

@Suite struct SiteFileTests {
    @Test(arguments: [
        "gzip", "GZip", "x-gzip", "br, gzip", "gzip;q=1", "gzip; q=0.001", "gzip ;Q=1.000", "*", "*;q=0.5",
        "br;q=1, gzip;q=0.1", "*;q=0, gzip", "gzip,*;q=0", ",, gzip ,,", "identity;q=1, gzip",
    ])
    func sendsTheCompressedFormWhenTheClientAcceptsIt(accept: String) async throws {
        for target in ["/", "/index.html"] {
            let response = await get(target, [("accept-encoding", accept)])
            #expect(response.headers["content-encoding"] == "gzip")
            #expect(response.headers["content-type"] == "text/html; charset=utf-8")
            #expect(response.headers["content-length"] == "\(packed.count)")
            #expect(response.headers["vary"] == "accept-encoding")
            #expect(try await content(of: response) == packed)
        }
    }

    @Test(arguments: [
        "", "identity", "br", "gzip;q=0", "gzip;q=0.000", "gzip;q=0, *", "*;q=0", "gzip, gzip;q=0", "gzip;q=",
        "gzip;q=2", "gzip;q=1.001", "gzip;q=-1", "gzip;q=0.0001", "gzip;q=1.0000", "gzip;q=0x1", "gzip;q=.5",
        "gzip;q=0,5", "gzip;level=1", "gzip;q=1;q=0", "gzip;;;", "\"gzip\"", "gzipped", "g zip",
        "gzip\u{301}",
        ";;;,;=,q=1", "gzip;q=１", "g\u{0}zip\r\n", String(repeating: "gzip;q=0,", count: 20_000),
        String(repeating: ",", count: 100_000), "gzip;q=" + String(repeating: "9", count: 100_000),
    ])
    func sendsThePlainFormOtherwise(accept: String) async throws {
        let response = await get("/", [("accept-encoding", accept)])
        #expect(response.status == .ok)
        #expect(response.headers["content-encoding"] == nil)
        #expect(response.headers["vary"] == "accept-encoding")
        #expect(try await content(of: response) == text)
    }

    @Test func readsEveryFieldOfTheHeader() async {
        let added = await get("/", [("accept-encoding", "br"), ("accept-encoding", "gzip")])
        #expect(added.headers["content-encoding"] == "gzip")
        let refused = await get("/", [("accept-encoding", "gzip"), ("accept-encoding", "gzip;q=0")])
        #expect(refused.headers["content-encoding"] == nil)
    }

    @Test func theCompressedFileHasNoAddressOfItsOwn() async throws {
        #expect(await get("/index.html.gz").status == .notFound)
        // Without a file of the name before `.gz`, it is an ordinary file.
        let archive = await get("/archive.tar.gz", [("accept-encoding", "gzip")])
        #expect(archive.status == .ok)
        #expect(archive.headers["content-encoding"] == nil)
        #expect(try await content(of: archive) == packed)
        let single = await get("/small.txt", [("accept-encoding", "gzip")])
        #expect(single.headers["content-encoding"] == nil)
        #expect(single.headers["vary"] == "accept-encoding")
    }

    @Test func tagsAreStrongAndFollowTheContent() async throws {
        let plain = try await tag(of: "/")
        #expect(plain.wholeMatchesHash(suffix: ""))
        #expect(try await tag(of: "/", accepting: "gzip").wholeMatchesHash(suffix: "-gzip"))
        // Equal content gives equal tags, and one changed byte gives another.
        #expect(try await tag(of: "/small.txt") == plain)
        #expect(try await tag(of: "/other.wasm") != plain)
        #expect(try await tag(of: "/archive.tar.gz") != plain)
    }

    @Test(arguments: ["TAG", "W/TAG", "*", "\"a\", TAG", "\"a\" ,\tW/TAG , \"b\"", ",,TAG,"])
    func answersNotModifiedForACurrentCopy(pattern: String) async throws {
        for (accept, method) in [("", Method.get), ("gzip", .get), ("", .head), ("gzip", .head)] {
            let current = try await tag(of: "/", accepting: accept)
            let condition = pattern.split(separator: "TAG", omittingEmptySubsequences: false)
                .joined(separator: current)
            let response = await get(
                "/", [("accept-encoding", accept), ("if-none-match", condition)], method: method)
            #expect(response.status == .notModified)
            #expect(try await content(of: response) == [])
            #expect(response.headers["etag"] == current)
            #expect(response.headers["vary"] == "accept-encoding")
            #expect(response.headers["cache-control"] == "no-cache")
            for name in ["content-length", "content-type", "content-encoding"] {
                #expect(response.headers[name] == nil, "\(name)")
            }
        }
    }

    @Test(arguments: [
        "", "\"\"", "\"a\"", "w/TAG", "W/W/TAG", "W/ TAG", "TAG\u{301}", "xTAG", "\"*\"", "**", "W/*", "W/",
        String(repeating: "\"a\",", count: 20_000), String(repeating: "W/", count: 100_000),
    ])
    func sendsTheContentForAnotherCopy(pattern: String) async throws {
        let current = try await tag(of: "/")
        let condition = pattern.split(separator: "TAG", omittingEmptySubsequences: false)
            .joined(separator: current)
        let response = await get("/", [("if-none-match", condition)])
        #expect(response.status == .ok)
        #expect(try await content(of: response) == text)
    }

    @Test func aCopyOfOneFormDoesNotStandForTheOther() async throws {
        let plain = try await tag(of: "/")
        let compressed = try await tag(of: "/", accepting: "gzip")
        #expect(plain != compressed)
        #expect(await get("/", [("if-none-match", compressed)]).status == .ok)
        #expect(await get("/", [("if-none-match", plain), ("accept-encoding", "gzip")]).status == .ok)
        let second = await get("/", [("if-none-match", "\"a\""), ("if-none-match", plain)])
        #expect(second.status == .notModified)
    }

    @Test func headDescribesTheChosenFormWithoutSendingIt() async throws {
        for (accept, expected) in [("", text), ("gzip", packed)] {
            let response = await get("/", [("accept-encoding", accept)], method: .head)
            #expect(response.headers["content-length"] == "\(expected.count)")
            #expect(response.headers["etag"] == (try await tag(of: "/", accepting: accept)))
            #expect(try await content(of: response) == [])
        }
    }

    @Test func otherMethodsAreRefused() async {
        #expect(await get("/", [("if-none-match", "*")], method: .post).status == .methodNotAllowed)
    }
}

extension String {
    fileprivate func wholeMatchesHash(suffix: String) -> Bool {
        let end = suffix + "\""
        guard hasPrefix("\""), hasSuffix(end) else { return false }
        let digits = dropFirst().dropLast(end.count)
        return digits.count == 32 && digits.allSatisfy(\.isHexDigit)
    }
}
