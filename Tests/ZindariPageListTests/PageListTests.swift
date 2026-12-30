import Testing

@testable import ZindariPageList

private func page(_ route: String, type: String = "Page", at path: String? = nil) -> SourceFile {
    SourceFile(
        path: path ?? "Pages/\(type).swift",
        content: "struct \(type): Component {\n    static let route = Route(\(route))\n}\n")
}

private func problems(_ files: SourceFile...) -> [String] {
    do throws(PageProblems) {
        _ = try PageList(files)
        return []
    } catch {
        return error.list.map(\.description)
    }
}

@Suite struct PageListTests {
    @Test func writesTheListThatTheApplicationUses() throws {
        let home = SourceFile(
            path: "Pages/HomePage.swift",
            content: """
                struct HomePage: Component {
                    static let route = Route("/")
                    let context: PageContext
                }
                """)
        let line = page(#""/orders/{id}/{line}", Int64.self, Int.self"#, type: "LinePage")
        #expect(
            try PageList([line, home]).source == """
                import ZindariUI

                extension Page {
                    /// The pages in the folder `Pages`. The most specific address comes first.
                    static func discovered(context: PageContext) -> [Page] {
                        var pages: [Page] = []
                        pages.append(Page(HomePage.route) { HomePage(context: context) })
                        pages.append(Page(LinePage.route) { LinePage(id: $0, line: $1) })
                        return pages
                    }
                }

                """)
    }

    @Test func needsNoContextIfNoPageUsesIt() throws {
        #expect(try PageList([page(#""/""#)]).source.contains("static func discovered() -> [Page]"))
    }

    @Test func specificAddressesComeFirstInEveryOrderOfFiles() throws {
        let expected = [
            "/", "/orders", "/{name}", "/orders/new", "/orders/recent", "/orders/{id}", "/{area}/new",
            "/{area}/{id}",
        ]
        let files = expected.enumerated().map { index, pattern in
            page("\"\(pattern)\"", type: "Page\(expected.count - index)")
        }
        let source = try PageList(files).source
        for shift in files.indices {
            let rotated = Array(files[shift...] + files[..<shift])
            for order in [rotated, rotated.reversed()] {
                let list = try PageList(order)
                #expect(list.pages.map(\.pattern.text) == expected)
                #expect(list.source == source)
            }
        }
    }

    @Test(arguments: [
        ("/orders", "/orders"), ("/orders/{id}", "/orders/{name}"), ("/", "/"),
        ("/caf\u{e9}", "/cafe\u{301}"),
    ])
    func rejectsTwoPagesWithTheSameAddress(first: String, second: String) {
        let found = problems(
            page("\"\(second)\"", type: "B", at: "Pages/Z/B.swift"),
            page("\"\(first)\"", type: "A", at: "Pages/A.swift"))
        #expect(
            found == [
                "Pages/Z/B.swift:2: error: \(second) accepts the same addresses as \(first) in Pages/A.swift:2"
            ])
    }

    @Test func rejectsAFileWithoutARoute() {
        let helper = SourceFile(path: "Pages/Row.swift", content: "struct Row: Component {}\n")
        #expect(
            problems(helper) == [
                "Pages/Row.swift:1: error: a file in Pages needs a type with `static let route = Route(\"/…\")`"
            ])
    }

    @Test func rejectsTwoPagesInOneFile() {
        let first = page(#""/a""#, type: "First")
        let both = SourceFile(
            path: "Pages/Both.swift", content: first.content + page(#""/b""#, type: "Second").content)
        #expect(
            problems(both) == [
                "Pages/Both.swift:5: error: a file can contain one page, but this one has First and Second"
            ])
    }

    @Test func reportsAllProblemsAtOnce() {
        let empty = SourceFile(path: "Pages/Empty.swift", content: "")
        #expect(
            problems(empty, page(#""/a""#, type: "A"), page(#""b""#), page(#""/a""#, type: "C")).count == 3)
    }

    @Test(arguments: [
        ("orders", "must start with a slash"), ("/orders/", "empty or incomplete part"),
        ("//", "empty or incomplete part"), ("/{id", "empty or incomplete part"),
        ("/{}", "empty or incomplete part"),
        ("/{id}/{id}", "two values with the same name"), ("/{order-id}", "cannot be the name of a property"),
        ("/{1}", "cannot be the name of a property"),
    ])
    func rejectsAnInvalidPattern(pattern: String, reason: String) throws {
        let found = try #require(problems(page("\"\(pattern)\"")).first)
        #expect(found.hasPrefix("Pages/Page.swift:2: error: the route \(pattern) "))
        #expect(found.contains(reason))
    }
}
