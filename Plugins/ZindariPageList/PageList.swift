/// The pages of a target, in the order in which the application tries them.
struct PageList {
    let pages: [PageDeclaration]

    init(_ files: [SourceFile]) throws(PageProblems) {
        var pages: [PageDeclaration] = []
        var problems: [PageProblem] = []
        for file in files {
            do throws(PageProblems) {
                pages.append(try PageDeclaration(file))
            } catch {
                problems += error.list
            }
        }
        pages.sort { first, second in
            guard first.pattern.hasSameForm(as: second.pattern) else {
                return first.pattern.precedes(second.pattern)
            }
            return first.path < second.path
        }
        for (first, second) in zip(pages, pages.dropFirst())
        where first.pattern.hasSameForm(as: second.pattern) {
            problems.append(
                PageProblem(
                    path: second.path, line: second.line,
                    message: "\(second.pattern.text) accepts the same addresses as "
                        + "\(first.pattern.text) in \(first.path):\(first.line)"))
        }
        guard problems.isEmpty else { throw PageProblems(list: problems) }
        self.pages = pages
    }

    /// Contains no paths, so that builds in different folders are identical. Separate statements keep the compiler fast,
    /// which would examine all closures of one long list together.
    var source: String {
        let parameter = pages.contains(where: \.needsContext) ? "context: PageContext" : ""
        let statements = pages.map { page in
            """
                    pages.append(Page(\(page.typeName).route) { \(page.typeName)(\(Self.arguments(of: page))) })

            """
        }
        return """
            import ZindariUI

            extension Page {
                /// The pages in the folder `Pages`. The most specific address comes first.
                static func discovered(\(parameter)) -> [Page] {
                    var pages: [Page] = []
            \(statements.joined())\
                    return pages
                }
            }

            """
    }

    private static func arguments(of page: PageDeclaration) -> String {
        let values = page.pattern.valueNames.enumerated().map { "\($1): $\($0)" }
        return (values + (page.needsContext ? ["context: context"] : [])).joined(separator: ", ")
    }
}
