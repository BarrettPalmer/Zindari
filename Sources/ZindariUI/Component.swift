@_exported import ZindariRouter
@_exported import ZindariSignals

/// A reusable piece of user interface.
///
/// `body` runs once, when the component is mounted. Afterwards only the closures that read a reactive
/// value run again, so create signals, computed values and effects from `scope` inside `body`.
public protocol Component {
    @ElementBuilder func body(in scope: Scope) -> Element
}

/// Collects child elements.
///
/// `if` and `switch` are intentionally unsupported. `body` runs once, so a plain conditional would look
/// reactive without being so. Use `Show` and `ForEach` for content that changes.
@resultBuilder
public enum ElementBuilder {
    public static func buildExpression<Content: Component>(_ component: Content) -> [Element] {
        [.component { component.body(in: $0) }]
    }

    public static func buildExpression(_ element: Element) -> [Element] {
        [element]
    }

    public static func buildBlock(_ parts: [Element]...) -> [Element] {
        parts.flatMap { $0 }
    }

    public static func buildArray(_ parts: [[Element]]) -> [Element] {
        parts.flatMap { $0 }
    }

    public static func buildFinalResult(_ elements: [Element]) -> Element {
        elements.count == 1 ? elements[0] : .group(elements)
    }
}
