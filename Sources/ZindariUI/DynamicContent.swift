/// Shows content only while a condition holds.
///
/// The content is created when the condition becomes true and removed, together with its state, when it becomes
/// false. A change that leaves the condition as it was does nothing.
public struct Show: Component {
    private let condition: () -> Bool
    private let content: () -> Element
    private let alternative: (() -> Element)?

    public init(when condition: @escaping () -> Bool, @ElementBuilder content: @escaping () -> Element) {
        self.condition = condition
        self.content = content
        alternative = nil
    }

    public init(
        when condition: @escaping () -> Bool,
        @ElementBuilder content: @escaping () -> Element,
        @ElementBuilder otherwise alternative: @escaping () -> Element
    ) {
        self.condition = condition
        self.content = content
        self.alternative = alternative
    }

    public func body(in scope: Scope) -> Element {
        let holds = scope.computed(condition)
        return .dynamic { [content, alternative] in
            if holds.value { return [KeyedElement(key: 1) { _ in content() }] }
            guard let alternative else { return [] }
            return [KeyedElement(key: 0) { _ in alternative() }]
        }
    }
}

/// Shows one row for each item, and keeps each row's nodes and state while its identifier stays in the list.
///
/// `content` runs once per row. It receives the item as a reactive value, so read `item.value` inside closures.
/// Identifiers must be unique; a repeated one is a programming error.
public struct ForEach<Item: Equatable, ID: Hashable>: Component {
    private let items: () -> [Item]
    private let id: (Item) -> ID
    private let content: (Computed<Item>) -> Element

    public init(
        _ items: @escaping () -> [Item],
        id: @escaping (Item) -> ID,
        @ElementBuilder content: @escaping (Computed<Item>) -> Element
    ) {
        self.items = items
        self.id = id
        self.content = content
    }

    public func body(in scope: Scope) -> Element {
        let rows = RowItems<Item, ID>(scope: scope)
        return .dynamic { [items, id, content] in
            rows.update(to: items(), id: id).map { row in
                KeyedElement(key: row.key) { rowScope in
                    content(rowScope.computed { row.item.value })
                }
            }
        }
    }
}

/// Gives every identifier a small integer key and a signal that holds its latest item.
private final class RowItems<Item: Equatable, ID: Hashable> {
    struct Row {
        let key: Int
        let item: Signal<Item>
    }

    private let scope: Scope
    private var rows: [ID: Row] = [:]
    private var lastKey = 0

    init(scope: Scope) {
        self.scope = scope
    }

    func update(to items: [Item], id: (Item) -> ID) -> [Row] {
        var current: [ID: Row] = [:]
        current.reserveCapacity(items.count)
        let ordered = items.map { item in
            let identifier = id(item)
            guard current[identifier] == nil else {
                scope.runtime.fail("ForEach received two items with the same identifier")
            }
            let row = rows[identifier] ?? makeRow(for: item)
            row.item.value = item
            current[identifier] = row
            return row
        }
        rows = current
        return ordered
    }

    private func makeRow(for item: Item) -> Row {
        lastKey += 1
        return Row(key: lastKey, item: scope.signal(item))
    }
}
