struct SourceFile {
    let path: String
    let content: String
}

/// Something the developer has to correct. Editors and SwiftPM understand the form of its description.
struct PageProblem: Equatable, CustomStringConvertible {
    let path: String
    let line: Int
    let message: String

    var description: String { "\(path):\(line): error: \(message)" }
}

struct PageProblems: Error {
    let list: [PageProblem]
}

/// The page that a file declares: a type with `static let route = Route("/…", …)`.
struct PageDeclaration {
    let path: String
    let line: Int
    let typeName: String
    let pattern: AddressPattern
    /// Whether the type has a property `context`, which the application provides.
    let needsContext: Bool

    init(_ file: SourceFile) throws(PageProblems) {
        func problem(_ message: String, line: Int = 1) -> PageProblems {
            PageProblems(list: [PageProblem(path: file.path, line: line, message: message)])
        }

        let scan: PropertyScan
        do throws(Tokenizer.Unfinished) {
            scan = PropertyScan(try Tokenizer.tokens(of: file.content))
        } catch {
            throw problem("this text or comment has no end", line: error.line)
        }
        guard let route = scan.routes.first else {
            throw problem("a file in Pages needs a type with `static let route = Route(\"/…\")`")
        }
        if scan.routes.count > 1 {
            let types = scan.routes.map(\.typeName).joined(separator: " and ")
            throw problem("a file can contain one page, but this one has \(types)", line: scan.routes[1].line)
        }
        guard let text = route.pattern else {
            throw problem(
                "the address must be readable here: `static let route = Route(\"/…\")` with plain text",
                line: route.line)
        }
        do throws(AddressPattern.Invalid) {
            pattern = try AddressPattern(text)
        } catch {
            throw problem("the route \(text) \(error.reason)", line: route.line)
        }
        path = file.path
        line = route.line
        typeName = route.typeName
        needsContext = scan.typesWithContext.contains(route.typeName)
    }
}
