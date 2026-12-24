public struct Text: Component {
    private let content: TextContent

    public init(_ text: String) {
        content = .fixed(text)
    }

    public init(_ text: @escaping () -> String) {
        content = .reactive(text)
    }

    public func body(in scope: Scope) -> Element {
        return .text(.body, content)
    }
}

public struct Heading: Component {
    private let level: HeadingLevel
    private let content: TextContent

    public init(_ text: String, level: HeadingLevel = .one) {
        self.level = level
        content = .fixed(text)
    }

    public init(level: HeadingLevel = .one, _ text: @escaping () -> String) {
        self.level = level
        content = .reactive(text)
    }

    public func body(in scope: Scope) -> Element {
        return .text(.heading(level), content)
    }
}

public struct Button: Component {
    private let label: TextContent
    private let action: () -> Void

    public init(_ label: String, action: @escaping () -> Void) {
        self.label = .fixed(label)
        self.action = action
    }

    public init(action: @escaping () -> Void, label: @escaping () -> String) {
        self.label = .reactive(label)
        self.action = action
    }

    public func body(in scope: Scope) -> Element {
        return .button(label: label, action: action)
    }
}

/// An editable line of text, bound to a signal in both directions.
public struct TextField: Component {
    private let label: TextContent
    private let text: Signal<String>

    public init(_ label: String, text: Signal<String>) {
        self.label = .fixed(label)
        self.text = text
    }

    public init(text: Signal<String>, label: @escaping () -> String) {
        self.label = .reactive(label)
        self.text = text
    }

    public func body(in scope: Scope) -> Element {
        return .textField(label: label, text: text)
    }
}

public struct VStack: Component {
    private let content: Element

    public init(@ElementBuilder content: () -> Element) {
        self.content = content()
    }

    public func body(in scope: Scope) -> Element {
        return .stack(.vertical, [content])
    }
}

public struct HStack: Component {
    private let content: Element

    public init(@ElementBuilder content: () -> Element) {
        self.content = content()
    }

    public func body(in scope: Scope) -> Element {
        return .stack(.horizontal, [content])
    }
}
