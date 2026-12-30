/// Finds the properties `route` and `context` of the types in a file.
struct PropertyScan {
    struct RouteProperty {
        let typeName: String
        let line: Int
        /// The address pattern, or `nil` if it is not written as plain text.
        let pattern: String?
    }

    private static let typeKeywords: Set = ["struct", "class", "enum", "actor", "extension"]
    private static let modifiers: Set = [
        "public", "package", "internal", "fileprivate", "private", "nonisolated", "static",
    ]

    private(set) var routes: [RouteProperty] = []
    private(set) var typesWithContext: Set<String> = []
    private let tokens: [Token]
    /// The braces around the current token. Those that do not belong to a type have no name.
    private var scopes: [String?] = []
    private var nextScope: String?

    init(_ tokens: [Token]) {
        self.tokens = tokens
        for index in tokens.indices { visit(index) }
    }

    private func word(at index: Int) -> String? {
        guard tokens.indices.contains(index), case .word(let word) = tokens[index].kind else { return nil }
        return word
    }

    private func hasSymbol(_ symbol: Character, at index: Int) -> Bool {
        tokens.indices.contains(index) && tokens[index].kind == .symbol(symbol)
    }

    private mutating func visit(_ index: Int) {
        switch tokens[index].kind {
        case .symbol("{"):
            scopes.append(nextScope)
            nextScope = nil
        case .symbol("}"): _ = scopes.popLast()
        case .word(let keyword) where Self.typeKeywords.contains(keyword): nextScope = typeName(after: index)
        case .word("let"), .word("var"): visitProperty(index)
        default: break
        }
    }

    private func typeName(after index: Int) -> String? {
        // `class` also begins members, such as `class func`.
        guard var name = word(at: index + 1), !["func", "var", "let"].contains(name) else { return nil }
        var position = index + 2
        while hasSymbol(".", at: position), let part = word(at: position + 1) {
            name += ".\(part)"
            position += 2
        }
        return name
    }

    private mutating func visitProperty(_ index: Int) {
        let names = scopes.compactMap(\.self)
        // Types inside functions are invisible to the list.
        guard !names.isEmpty, names.count == scopes.count else { return }
        let typeName = names.joined(separator: ".")
        let isStatic = tokens[..<index].reversed().lazy
            .map { token in if case .word(let word) = token.kind { word } else { "" } }
            .prefix { Self.modifiers.contains($0) }
            .contains("static")
        switch word(at: index + 1) {
        case "route" where isStatic:
            let pattern = word(at: index) == "let" ? pattern(after: index + 1) : nil
            routes.append(RouteProperty(typeName: typeName, line: tokens[index].line, pattern: pattern))
        case "context" where !isStatic: typesWithContext.insert(typeName)
        default: break
        }
    }

    /// Reads `= Route("…"`, with or without a type before it.
    private func pattern(after name: Int) -> String? {
        var index = name + 1
        if hasSymbol(":", at: index) {
            while index < tokens.count, !hasSymbol("=", at: index), !hasSymbol("{", at: index) { index += 1 }
        }
        guard hasSymbol("=", at: index), word(at: index + 1) == "Route", hasSymbol("(", at: index + 2),
            tokens.indices.contains(index + 3), case .text(let pattern) = tokens[index + 3].kind,
            hasSymbol(",", at: index + 4) || hasSymbol(")", at: index + 4)
        else { return nil }
        return pattern
    }
}
