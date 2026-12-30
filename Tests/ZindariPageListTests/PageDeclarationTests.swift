import Testing

@testable import ZindariPageList

private func declaration(in content: String) throws -> PageDeclaration {
    try PageDeclaration(SourceFile(path: "Pages/Sample.swift", content: content))
}

/// The tool reads Swift without a parser. These cases show where that could go wrong.
@Suite struct PageDeclarationTests {
    @Test(arguments: [
        #"struct Sample { static let route = Route("/right") }"#,
        #"public struct Sample: Component { public static let route: Route<Void> = Route("/right") }"#,
        #"struct Sample { static public let route = Route(\#n  "/right"\#n) }"#,
        #"struct Sample {} extension Sample { static let route = Route("/right") }"#,
        #"// static let route = Route("/wrong")\#nstruct Sample { static let route = Route("/right") }"#,
        #"/* { /* " */ { */ struct Sample { static let route = Route("/right") }"#,
        ##"let a = #"}"{"#; let b = "\"{"; struct Sample { static let route = Route("/right") }"##,
        #"let a = "\(names["}"] ?? "{")"; struct Sample { static let route = Route("/right") }"#,
        #"let a = """\#n } " { \#n"""; struct Sample { static let route = Route("/right") }"#,
        #"let route = Route("/wrong"); struct Sample { static let route = Route("/right") }"#,
        #"struct Row { let route: Int; func f() {} }; struct Sample { static let route = Route("/right") }"#,
        "#if os(WASI)\nimport A\n#endif\nstruct Sample { static let route = Route(\"/right\") }",
        #"final class Sample { class func f() {}; static let route = Route("/right") }"#,
    ])
    func findsTheRoute(content: String) throws {
        let page = try declaration(in: content)
        #expect(page.typeName == "Sample")
        #expect(page.pattern.text == "/right")
        #expect(!page.needsContext)
    }

    @Test func namesNestedTypesInFull() throws {
        let nested = #"enum Shop { struct Sample { static let route = Route("/") } }"#
        #expect(try declaration(in: nested).typeName == "Shop.Sample")
        let extended = #"extension Shop.Area { struct Sample { static let route = Route("/") } }"#
        #expect(try declaration(in: extended).typeName == "Shop.Area.Sample")
    }

    @Test func noticesTheContextOfThePageOnly() throws {
        let route = #"static let route = Route("/")"#
        #expect(try declaration(in: "struct Sample { \(route); let context: PageContext }").needsContext)
        #expect(
            try declaration(in: "struct Sample { let context: PageContext }; extension Sample { \(route) }")
                .needsContext)
        #expect(
            try !declaration(in: "struct Row { let context: Int }; struct Sample { \(route) }").needsContext)
        #expect(try !declaration(in: "struct Sample { \(route); func f() { let context = 1 } }").needsContext)
    }

    @Test(arguments: [
        #"static let route = homePage"#, #"static let route = Route(pattern)"#,
        #"static let route = Route("/\(area)")"#, #"static let route = Route("/caf\u{e9}")"#,
        #"static let route = Route("/a" + "/b")"#, #"static var route: Route<Void> { Route("/a") }"#,
        #"static let route: Route<Void> = .init("/a")"#,
    ])
    func refusesAnAddressThatItCannotRead(property: String) {
        #expect {
            try declaration(in: "\nstruct Sample { \(property) }")
        } throws: { error in
            (error as? PageProblems)?.list.first?.description
                == "Pages/Sample.swift:2: error: the address must be readable here: "
                + "`static let route = Route(\"/…\")` with plain text"
        }
    }

    @Test(arguments: [
        "let a = 1\nlet text = \"open\nstruct Sample {}", "let a = 1\n/* open",
        "let a = 1\nlet text = \"\\(open",
    ])
    func refusesUnfinishedSource(content: String) {
        #expect {
            try declaration(in: content)
        } throws: { error in
            (error as? PageProblems)?.list.first?.description
                == "Pages/Sample.swift:2: error: this text or comment has no end"
        }
    }

    @Test func aTypeInsideAFunctionIsNoPage() {
        #expect(throws: PageProblems.self) {
            try declaration(in: #"func make() { struct Sample { static let route = Route("/") } }"#)
        }
    }
}
