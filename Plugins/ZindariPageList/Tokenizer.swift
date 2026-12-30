/// A piece of Swift source.
struct Token: Equatable {
    enum Kind: Equatable {
        case word(String)
        /// Text in quotes, or `nil` if it contains escapes or other values.
        case text(String?)
        case symbol(Character)
    }

    let kind: Kind
    let line: Int
}

/// Splits Swift source into tokens and leaves out comments. It knows just enough to find a page's route: it does not
/// understand regular expressions between slashes, and reads every branch of `#if`.
struct Tokenizer {
    struct Unfinished: Error {
        let line: Int
    }

    private let characters: [Character]
    private var position = 0
    private var line = 1

    static func tokens(of source: String) throws(Unfinished) -> [Token] {
        var tokenizer = Tokenizer(characters: Array(source))
        var tokens: [Token] = []
        while let token = try tokenizer.next() { tokens.append(token) }
        return tokens
    }

    private init(characters: [Character]) {
        self.characters = characters
    }

    private func starts(with text: String) -> Bool {
        characters[position...].starts(with: text)
    }

    private mutating func advance(by count: Int = 1) {
        for character in characters[position...].prefix(count) where character.isNewline { line += 1 }
        position = min(position + count, characters.count)
    }

    private mutating func next() throws(Unfinished) -> Token? {
        while position < characters.count {
            let character = characters[position]
            if starts(with: "//") {
                while position < characters.count, !characters[position].isNewline { advance() }
            } else if starts(with: "/*") {
                try skipComment()
            } else if character.isWhitespace || character == "`" {
                advance()
            } else if character == "\"" || character == "#", let text = try readText() {
                return text
            } else if Self.isPartOfWord(character) {
                return readWord()
            } else {
                advance()
                return Token(kind: .symbol(character), line: line)
            }
        }
        return nil
    }

    private static func isPartOfWord(_ character: Character) -> Bool {
        character.isLetter || character.isNumber || character == "_"
    }

    private mutating func readWord() -> Token {
        let word = characters[position...].prefix(while: Self.isPartOfWord)
        position += word.count
        return Token(kind: .word(String(word)), line: line)
    }

    /// Comments can contain comments.
    private mutating func skipComment() throws(Unfinished) {
        let start = line
        var depth = 0
        repeat {
            guard position < characters.count else { throw Unfinished(line: start) }
            if starts(with: "/*") {
                depth += 1
                advance(by: 2)
            } else if starts(with: "*/") {
                depth -= 1
                advance(by: 2)
            } else {
                advance()
            }
        } while depth > 0
    }

    /// Returns `nil` if the position is at a number sign that does not begin a text, such as in `#if`.
    private mutating func readText() throws(Unfinished) -> Token? {
        let start = line
        let signs = String(characters[position...].prefix { $0 == "#" })
        guard characters[position...].dropFirst(signs.count).first == "\"" else { return nil }
        let isLong = characters[position...].dropFirst(signs.count).starts(with: "\"\"\"")
        let quotes = isLong ? "\"\"\"" : "\""
        advance(by: signs.count + quotes.count)

        var content = ""
        var isPlain = true
        while !starts(with: quotes + signs) {
            guard position < characters.count, isLong || !characters[position].isNewline else {
                throw Unfinished(line: start)
            }
            if starts(with: "\\" + signs) {
                isPlain = false
                advance(by: 1 + signs.count)
                if starts(with: "(") { try skipParentheses() } else { advance() }
            } else {
                content.append(characters[position])
                advance()
            }
        }
        advance(by: quotes.count + signs.count)
        return Token(kind: .text(isPlain ? content : nil), line: start)
    }

    /// A value inside a text is code, which can contain further texts.
    private mutating func skipParentheses() throws(Unfinished) {
        let start = line
        var depth = 0
        repeat {
            guard let token = try next() else { throw Unfinished(line: start) }
            if token.kind == .symbol("(") { depth += 1 }
            if token.kind == .symbol(")") { depth -= 1 }
        } while depth > 0
    }
}
