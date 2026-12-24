import Foundation
import Testing
import ZindariModels

@Suite struct JSONParsingTests {
    private func parse(_ text: String) throws -> JSONValue {
        try JSONValue(parsing: text)
    }

    @Test func readsEveryKindOfValue() throws {
        #expect(try parse(" null ") == .null)
        #expect(try parse("[true,false]") == .array([.bool(true), .bool(false)]))
        #expect(try parse("-0") == .integer(0))
        #expect(try parse("9223372036854775807") == .integer(.max))
        #expect(try parse("-12.5e-1") == .double(-1.25))
        #expect(try parse("1e3") == .double(1000))
        #expect(try parse(#""a\"\\\/\b\f\n\r\t\u00e9\ud83c\udf89""#) == .string("a\"\\/\u{8}\u{C}\n\r\té🎉"))
        #expect(try parse("[ ]") == .array([]))
        #expect(try parse("{ }") == .object(JSONObject()))
    }

    @Test(arguments: [
        "", " ", "nul", "tru", "[1,]", "[1 2]", "[", "{\"a\"}", "{\"a\":1,}", "{a:1}", "{\"a\":1,\"a\":2}",
        "01", "+1",
        "1.", ".5", "1e", "-", "1e999", "NaN", "\"a", "\"\n\"", "\"\\x\"", "\"\\u12\"", "\"\\ud800\"",
        "\"\\udc00\"",
        "\"\\ud83c\\u0041\"", "1 2", "]", "'a'", "\u{FEFF}1",
    ])
    func rejectsInvalidText(_ text: String) {
        #expect(throws: JSONError.self) { try parse(text) }
    }

    @Test func rejectsInvalidUTF8() {
        for bytes: [UInt8] in [[0xFF], [0xC0, 0x80], [0xED, 0xA0, 0x80], [0xE2, 0x82]] {
            #expect(throws: JSONError.self) { try JSONValue(parsing: [0x22] + bytes + [0x22]) }
        }
    }

    @Test func limitsDepth() throws {
        let deepest = String(repeating: "[", count: 128) + String(repeating: "]", count: 128)
        _ = try parse(deepest)
        #expect(throws: JSONError.tooDeep(limit: 128)) { try parse("[" + deepest + "]") }
    }

    @Test func randomBytesNeverTrap() throws {
        var generator = SystemRandomNumberGenerator()
        let alphabet = Array("{}[]\",:\\u0123456789eE+-.truefalsn \u{E9}".utf8)
        for _ in 0..<20_000 {
            let count = Int.random(in: 0..<24, using: &generator)
            let bytes = (0..<count).map { _ in alphabet.randomElement(using: &generator) ?? 0 }
            // Most random input is invalid. Only a trap would be a failure here.
            guard let value = try? JSONValue(parsing: bytes) else { continue }
            let again = try JSONValue(parsing: value.bytes)
            #expect(again == value)
        }
    }

    /// Foundation serves as an independent reference. Zindari itself does not use it.
    @Test func agreesWithFoundation() throws {
        let text =
            #"{"b":[1,2.5,-3e2,true,null,"\u0000\u001f\"\\/é🎉"],"a":{"nested":{"deep":[[],{}]}},"c":0.1}"#
        let written = Data(try parse(text).bytes)
        let expected = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? NSDictionary
        #expect(try JSONSerialization.jsonObject(with: written) as? NSDictionary == expected)
    }
}

private struct Author: ModelObject, Equatable {
    var name: String

    init(name: String) { self.name = name }
    init(from object: JSONObject) throws(JSONError) { name = try object.read("name") }
    func write(to object: inout JSONObject) { object.write(name, as: "name") }
}

private struct Article: ModelObject, Equatable {
    var id = 1
    var views: Int64 = .max
    var rating = 4.5
    var isPublished = true
    var author = Author(name: "Ada")
    var tags = ["a", "b"]
    var subtitle: String?

    init() {}

    init(from object: JSONObject) throws(JSONError) {
        id = try object.read("id")
        views = try object.read("views")
        rating = try object.read("rating")
        isPublished = try object.read("isPublished")
        author = try object.read("author")
        tags = try object.read("tags")
        subtitle = try object.read("subtitle")
    }

    func write(to object: inout JSONObject) {
        object.write(id, as: "id")
        object.write(views, as: "views")
        object.write(rating, as: "rating")
        object.write(isPublished, as: "isPublished")
        object.write(author, as: "author")
        object.write(tags, as: "tags")
        object.write(subtitle, as: "subtitle")
    }
}

@Suite struct ModelTests {
    @Test func modelsSurviveARoundTrip() throws {
        var article = Article()
        #expect(try Article(json: JSONValue(parsing: article.json.bytes)) == article)
        article.subtitle = ""
        #expect(try Article(json: JSONValue(parsing: article.json.bytes)) == article)
    }

    @Test func outputIsStable() {
        let expected =
            #"{"id":1,"views":9223372036854775807,"rating":4.5,"isPublished":true,"#
            + #""author":{"name":"Ada"},"tags":["a","b"]}"#
        #expect(String(decoding: Article().json.bytes, as: UTF8.self) == expected)
    }

    @Test func errorsNameTheField() {
        func failure(_ change: (inout JSONObject) -> Void) -> JSONError? {
            var object = JSONObject()
            Article().write(to: &object)
            change(&object)
            do throws(JSONError) {
                _ = try Article(from: object)
                return nil
            } catch {
                return error
            }
        }
        #expect(failure { $0.set(.string("1"), for: "id") } == .wrongType(field: "id"))
        #expect(failure { $0.set(.double(1.5), for: "id") } == .wrongType(field: "id"))
        #expect(failure { $0.set(.object(JSONObject()), for: "author") } == .missingField("author.name"))
        #expect(failure { $0.set(.array([.null]), for: "tags") } == .wrongType(field: "tags"))
        #expect(failure { $0.set(.null, for: "subtitle") } == nil)
        #expect(failure { $0.set(.null, for: "unknown") } == nil)
    }
}
