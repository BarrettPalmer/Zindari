import ZindariWeb

/// Measures changes to the structure of a keyed list.
public struct ListApp: Component {
    private struct Item: Equatable {
        let id: Int
    }

    private let count: Int

    public init(count: Int) {
        self.count = count
    }

    public func body(in scope: Scope) -> Element {
        let items = scope.signal((0..<count).map { Item(id: $0) })
        let nextID = scope.signal(count)
        Button("Move last to front") { items.value.insert(items.value.removeLast(), at: 0) }
        Button("Reverse") { items.value.reverse() }
        Button("Add 100") {
            items.value += (0..<100).map { Item(id: nextID.value + $0) }
            nextID.value += 100
        }
        Button("Remove 100") { items.value.removeFirst(100) }
        VStack {
            ForEach({ items.value }, id: { $0.id }) { item in
                Text { "Item \(item.value.id)" }
            }
        }
    }
}
