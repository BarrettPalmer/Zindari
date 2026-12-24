/// Connects a component tree to a render host and keeps each reactive binding up to date.
///
/// There is no virtual tree: every reactive text owns one effect that updates one node, and only dynamic content
/// compares keys to find the rows that were added, removed or moved.
public final class Mounter<Host: RenderHost> {
    private struct Placement {
        let parent: NodeID
        var sibling: NodeID?
        let fragment: Fragment
    }

    private let host: Host
    private let scope: Scope
    private let handlers = EventHandlers()
    private let content = Fragment()
    private var address: Signal<Address?>?
    private var lastNodeID: UInt32 = NodeID.root.rawValue

    public init(host: Host, runtime: ReactiveRuntime = ReactiveRuntime()) {
        self.host = host
        self.scope = Scope(runtime: runtime)
    }

    /// Receives errors thrown by effects anywhere in the tree. Install it before mounting.
    public func onError(_ handler: @escaping (any Error) -> Void) {
        scope.onError(handler)
    }

    public func mount<Root: Component>(_ root: Root) {
        scope.runtime.batch {
            mount(
                .component { root.body(in: $0) }, at: Placement(parent: .root, fragment: content),
                scope: scope)
        }
        host.commit()
    }

    /// Mounts an application with pages. `makeRoot` receives the current address, which is `nil` if it cannot be read.
    public func mount<Root: Component>(at start: Address?, _ makeRoot: (Computed<Address?>) -> Root) {
        let address = scope.signal(start)
        self.address = address
        mount(makeRoot(scope.computed { address.value }))
    }

    /// Shows the page at another address. Returns false if the application was mounted without one.
    public func navigate(to destination: Address?) -> Bool {
        guard let address else { return false }
        update { address.value = destination }
        return true
    }

    /// Applies changes that come from outside the interface, such as a response from a server.
    public func update(_ change: () -> Void) {
        scope.runtime.batch(change)
        host.commit()
    }

    /// Runs the action registered for an event. Events for unknown nodes are ignored, because a removed
    /// node can still have an event in flight.
    public func dispatch(_ event: EventKind, to node: NodeID) {
        guard event == .press, let action = handlers.press[node] else { return }
        update(action)
    }

    /// Delivers the text that a user entered into a text field.
    public func dispatchInput(_ text: String, to node: NodeID) {
        guard let action = handlers.input[node] else { return }
        update { action(text) }
    }

    public func unmount() {
        scope.dispose()
        for node in content.nodes { host.remove(node) }
        content.parts.removeAll()
        host.commit()
    }

    private func mount(_ element: Element, at place: Placement, scope: Scope) {
        switch element {
        case .text(let role, let content):
            let node = makeNode(kind(for: role), at: place)
            bind(content, scope: scope) { [host] in host.setText($0, of: node) }
        case .button(let label, let action):
            let node = makeNode(.button, at: place)
            bind(label, scope: scope) { [host] in host.setText($0, of: node) }
            handlers.press[node] = action
            scope.onCleanup { [handlers] in handlers.press[node] = nil }
            host.listen(for: .press, on: node)
        case .textField(let label, let text):
            mountTextField(label: label, text: text, at: place, scope: scope)
        case .link(let label, let address):
            let node = makeNode(.link, at: place)
            bind(label, scope: scope) { [host] in host.setText($0, of: node) }
            host.setAddress(address, of: node)
        case .stack(let axis, let children):
            let node = makeNode(.stack(axis), at: place)
            let inside = Placement(parent: node, fragment: Fragment())
            for child in children { mount(child, at: inside, scope: scope) }
        case .group(let children):
            for child in children { mount(child, at: place, scope: scope) }
        case .component(let makeBody):
            let componentScope = scope.makeChild()
            mount(makeBody(componentScope), at: place, scope: componentScope)
        case .dynamic(let makeElements):
            mountDynamic(makeElements, at: place, scope: scope)
        }
    }

    private func mountTextField(label: TextContent, text: Signal<String>, at place: Placement, scope: Scope) {
        let node = makeNode(.textField, at: place)
        bind(label, scope: scope) { [host] in host.setLabel($0, of: node) }
        // Reads the signal directly. A computed value would hide a change back to the previous text, and the field
        // would keep showing what the user typed.
        scope.effect { [host] in host.setText(text.value, of: node) }
        handlers.input[node] = { text.value = $0 }
        scope.onCleanup { [handlers] in handlers.input[node] = nil }
        host.listen(for: .input, on: node)
    }

    private func makeNode(_ kind: NodeKind, at place: Placement) -> NodeID {
        let node = insertNode(kind, at: place)
        place.fragment.parts.append(.node(node))
        return node
    }

    private func insertNode(_ kind: NodeKind, at place: Placement) -> NodeID {
        lastNodeID += 1
        let node = NodeID(rawValue: lastNodeID)
        host.create(node, kind: kind)
        host.insert(node, into: place.parent, before: place.sibling)
        return node
    }

    private func bind(_ content: TextContent, scope: Scope, show: @escaping (String) -> Void) {
        switch content {
        case .fixed(let text):
            show(text)
        case .reactive(let makeText):
            let text = scope.computed(makeText)
            scope.effect { show(text.value) }
        }
    }

    private func kind(for role: TextRole) -> NodeKind {
        switch role {
        case .body: .text
        case .heading(let level): .heading(level)
        }
    }
}

// MARK: Dynamic content

extension Mounter {
    private func mountDynamic(
        _ makeElements: @escaping () -> [KeyedElement], at place: Placement, scope: Scope
    ) {
        let region = Region(parent: place.parent, anchor: insertNode(.anchor, at: place))
        place.fragment.parts.append(.region(region))
        scope.effect { [self] in
            let elements = makeElements()
            // Values read while creating a row belong to that row, not to the whole region.
            scope.runtime.untracked { update(region, to: elements, scope: scope) }
        }
    }

    private func update(_ region: Region, to elements: [KeyedElement], scope: Scope) {
        guard !region.rows.elementsEqual(elements, by: { $0.key == $1.key }) else { return }
        let kept = removeRows(of: region, missingFrom: elements)
        var positions: [Int: Int] = [:]
        for (position, row) in kept.enumerated() { positions[row.key] = position }

        let keptPositions = elements.compactMap { positions[$0.key] }
        var staysInPlace = [Bool](repeating: false, count: kept.count)
        for (position, stays) in zip(keptPositions, longestIncreasingSubsequence(of: keptPositions)) {
            staysInPlace[position] = stays
        }

        // The node that each row has to precede: the start of the next row that stays, or the end of the region.
        var siblings = [NodeID](repeating: region.anchor, count: elements.count)
        var next = region.anchor
        for index in elements.indices.reversed() {
            siblings[index] = next
            guard let position = positions[elements[index].key], staysInPlace[position] else { continue }
            next = kept[position].fragment.firstNode ?? next
        }

        region.rows = zip(elements, siblings).map { element, sibling in
            guard let position = positions[element.key] else {
                return mountRow(element, in: region, before: sibling, scope: scope)
            }
            let row = kept[position]
            guard !staysInPlace[position] else { return row }
            for node in row.fragment.nodes { host.insert(node, into: region.parent, before: sibling) }
            return row
        }
    }

    private func removeRows(of region: Region, missingFrom elements: [KeyedElement]) -> [Region.Row] {
        let keys = Set(elements.map { $0.key })
        guard keys.count == elements.count else { scope.runtime.fail("dynamic content repeats a key") }
        return region.rows.filter { row in
            guard !keys.contains(row.key) else { return true }
            row.scope.dispose()
            for node in row.fragment.nodes { host.remove(node) }
            return false
        }
    }

    private func mountRow(
        _ element: KeyedElement, in region: Region, before sibling: NodeID, scope: Scope
    ) -> Region.Row {
        let row = Region.Row(key: element.key, scope: scope.makeChild(), fragment: Fragment())
        let place = Placement(parent: region.parent, sibling: sibling, fragment: row.fragment)
        mount(element.makeBody(row.scope), at: place, scope: row.scope)
        return row
    }
}

/// Actions by node. Kept apart from the mounter so that cleanups do not keep the mounter alive.
private final class EventHandlers {
    var press: [NodeID: () -> Void] = [:]
    var input: [NodeID: (String) -> Void] = [:]
}
