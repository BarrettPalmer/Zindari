import Testing
import ZindariRouter

@Suite struct AddressTests {
    private let difficult = [
        "", ".", "..", "...", "~", "~.", "~..", "~~", "~user", "a b", "a/b", "../admin", "\\", "%", "%2F",
        "%2e%2e",
        "?x=1", "#top", "\t//evil.example", "javascript:alert(1)", "é", "e\u{301}", "👩‍👩‍👧", "\0", "\r\n",
        "<script>",
    ]

    @Test func everyTextSurvivesARoundTrip() {
        for text in difficult {
            let address = Address(segments: ["orders", text, "end"])
            let result = Address(parsing: address.path)
            #expect(
                result?.segments.map { Array($0.utf8) } == address.segments.map { Array($0.utf8) },
                "\(address.path)")
        }
        #expect(Address(parsing: "/") == Address(segments: []))
        #expect(Address(segments: []).path == "/")
    }

    @Test func textNeverChangesTheStructureOfAPath() {
        for text in difficult {
            let path = Address(segments: [text, "end"]).path
            #expect(path.utf8.count { $0 == UInt8(ascii: "/") } == 2, "\(path)")
            #expect(path.utf8.allSatisfy { $0 > 0x20 && $0 < 0x7F && $0 != 0x5C && $0 != 0x3F && $0 != 0x23 })
            let first = path.dropFirst().split(separator: "/", omittingEmptySubsequences: false).first ?? ""
            #expect(!["", ".", ".."].contains(first))
        }
    }

    @Test(arguments: [
        "", "orders", "//orders", "/orders/", "/orders//1", "/.", "/orders/../admin", "/%2e%2e", "/%", "/%4",
        "/%zz",
        "/%ff", "/%C0%AF",
    ])
    func rejectsUnclearPaths(path: String) {
        #expect(Address(parsing: path) == nil)
    }

    @Test func ignoresQueryAndFragment() {
        #expect(Address(parsing: "/orders?next=/admin")?.segments == ["orders"])
        #expect(Address(parsing: "/#top/a")?.segments == [])
    }
}

@Suite struct RouteTests {
    private enum Tab: String, RouteParameter {
        case open, closed
        init?(routeText: String) { self.init(rawValue: routeText) }
        var routeText: String { rawValue }
    }

    @Test func buildsAndReadsAddresses() throws {
        let home = Route("/")
        let order = Route("/orders/{id}", Int64.self)
        let line = Route("/orders/{id}/lines/{name}", Int64.self, String.self)
        let list = Route("/{customer}/{tab}/{page}", String.self, Tab.self, Int.self)
        #expect(home.address().path == "/")
        #expect(order.address(-42).path == "/orders/-42")
        #expect(line.address(1, "a/b").path == "/orders/1/lines/a%2Fb")
        #expect(list.address("Ada", .closed, 3).path == "/Ada/closed/3")

        #expect(home.values(in: home.address()) != nil)
        #expect(order.values(in: order.address(.max)) == .max)
        #expect(try #require(line.values(in: line.address(1, "a/b"))) == (1, "a/b"))
        #expect(try #require(list.values(in: list.address("Ada", .open, 3))) == ("Ada", .open, 3))
    }

    @Test(arguments: [
        "/orders", "/orders/1/2", "/Orders/1", "/orders/x", "/orders/+1", "/orders/01", "/orders/1.0",
        "/orders/~",
    ])
    func rejectsOtherAddresses(path: String) throws {
        let address = try #require(Address(parsing: path))
        #expect(Route("/orders/{id}", Int64.self).values(in: address) == nil)
    }

    @Test func numbersThatDoNotFitAreNotFound() throws {
        let address = try #require(Address(parsing: "/orders/9223372036854775808"))
        #expect(Route("/orders/{id}", Int64.self).values(in: address) == nil)
    }

    @Test func patternsThatDoNotFitTheirTypesStop() async {
        await #expect(processExitsWith: .failure) { _ = Route("/orders/{id}") }
        await #expect(processExitsWith: .failure) { _ = Route("/orders", Int.self) }
        await #expect(processExitsWith: .failure) { _ = Route("orders") }
        await #expect(processExitsWith: .failure) { _ = Route("/orders/") }
        await #expect(processExitsWith: .failure) { _ = Route("/orders/{id", Int.self) }
    }
}
