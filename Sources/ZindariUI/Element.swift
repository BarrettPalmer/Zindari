/// Text that is either fixed or recomputed when the reactive values it reads change.
public enum TextContent {
    case fixed(String)
    case reactive(() -> String)
}

public enum StackAxis: Equatable, Sendable {
    case horizontal
    case vertical
}

public enum HeadingLevel: UInt8, Equatable, Sendable {
    case one = 1
    case two, three, four, five, six
}

public enum TextRole: Equatable, Sendable {
    case body
    case heading(HeadingLevel)
}

/// The platform-independent description of a user interface. Renderers interpret it; it never names a
/// platform concept such as an HTML tag.
public indirect enum Element {
    case text(TextRole, TextContent)
    case button(label: TextContent, action: () -> Void)
    /// An editable line of text. Typing writes to `text`, and changes to `text` appear in the field.
    case textField(label: TextContent, text: Signal<String>)
    case link(label: TextContent, address: Address)
    case stack(StackAxis, [Element])
    case group([Element])
    /// Defers a component until it is mounted, when it receives its own scope.
    case component((Scope) -> Element)
    /// Content that changes. The closure runs again when a value it reads changes. Elements whose key stays in the
    /// result keep their nodes and state.
    case dynamic(() -> [KeyedElement])
}

/// One item of dynamic content. Keys are unique within one `Element.dynamic`.
public struct KeyedElement {
    public let key: Int
    public let makeBody: (Scope) -> Element

    public init(key: Int, makeBody: @escaping (Scope) -> Element) {
        self.key = key
        self.makeBody = makeBody
    }
}
