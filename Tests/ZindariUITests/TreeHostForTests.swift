import ZindariUI

/// A host that keeps a real tree, so that tests can look at the result and not only at the operations.
final class TreeHost: RenderHost {
    private(set) var children: [NodeID: [NodeID]] = [.root: []]
    private(set) var text: [NodeID: String] = [:]
    private(set) var addresses: [NodeID: Address] = [:]
    private(set) var inserted = 0
    private(set) var created = 0
    private var parents: [NodeID: NodeID] = [:]

    /// The visible text below a node, in order.
    func lines(below node: NodeID = .root) -> [String] {
        (children[node] ?? []).flatMap { child in
            (text[child].map { [$0] } ?? []) + lines(below: child)
        }
    }

    func node(showing line: String) -> NodeID? {
        text.first { $0.value == line }?.key
    }

    func resetCounts() {
        inserted = 0
        created = 0
    }

    func create(_ node: NodeID, kind: NodeKind) {
        created += 1
        children[node] = []
    }

    func setText(_ line: String, of node: NodeID) { text[node] = line }
    func setLabel(_ label: String, of node: NodeID) {}
    func setAddress(_ address: Address, of node: NodeID) { addresses[node] = address }
    func listen(for event: EventKind, on node: NodeID) {}
    func commit() {}

    func insert(_ node: NodeID, into parent: NodeID, before sibling: NodeID?) {
        inserted += 1
        detach(node)
        let siblings = children[parent] ?? []
        let position = sibling.map { siblings.firstIndex(of: $0) ?? -1 } ?? siblings.count
        precondition(position >= 0, "The sibling is not in the parent")
        children[parent]?.insert(node, at: position)
        parents[node] = parent
    }

    func remove(_ node: NodeID) {
        detach(node)
        for child in children[node] ?? [] { remove(child) }
        children[node] = nil
        text[node] = nil
    }

    private func detach(_ node: NodeID) {
        guard let parent = parents.removeValue(forKey: node) else { return }
        children[parent]?.removeAll { $0 == node }
    }
}

/// Lets each test describe its own content.
struct Content: Component {
    private let content: () -> Element

    init(@ElementBuilder _ content: @escaping () -> Element) {
        self.content = content
    }

    func body(in scope: Scope) -> Element {
        return content()
    }
}
