import Testing
import ZindariUI

private final class RecordingHost: RenderHost {
    var operations: [String] = []
    var commits = 0

    func create(_ node: NodeID, kind: NodeKind) { operations.append("create \(node.rawValue) \(kind)") }
    func setText(_ text: String, of node: NodeID) { operations.append("text \(node.rawValue) \(text)") }
    func setLabel(_ label: String, of node: NodeID) { operations.append("label \(node.rawValue) \(label)") }
    func setAddress(_ address: Address, of node: NodeID) {
        operations.append("address \(node.rawValue) \(address.path)")
    }
    func insert(_ node: NodeID, into parent: NodeID, before sibling: NodeID?) {
        guard let sibling else {
            return operations.append("append \(node.rawValue) to \(parent.rawValue)")
        }
        operations.append("insert \(node.rawValue) into \(parent.rawValue) before \(sibling.rawValue)")
    }
    func listen(for event: EventKind, on node: NodeID) { operations.append("listen \(node.rawValue)") }
    func remove(_ node: NodeID) { operations.append("remove \(node.rawValue)") }
    func commit() { commits += 1 }
}

private struct Counter: Component {
    let onBody: () -> Void

    func body(in scope: Scope) -> Element {
        let count = scope.signal(0)
        let other = scope.signal(0)
        let isPositive = scope.computed { count.value > 0 }
        let _ = onBody()
        VStack {
            Text { "count \(count.value)" }
            Text { "positive \(isPositive.value)" }
            Text { "other \(other.value)" }
            Text("fixed")
            Button("add") { count.value += 1 }
            Button("both") {
                count.value += 1
                other.value += 1
            }
        }
    }
}

private struct Pair: Component {
    func body(in scope: Scope) -> Element {
        Heading("title", level: .two)
        HStack { for index in 0..<2 { Text("\(index)") } }
    }
}

@Suite struct MounterTests {
    private let host = RecordingHost()

    @Test func mountsStructureInOrderWithOneCommit() {
        Mounter(host: host).mount(Pair())
        #expect(
            host.operations == [
                "create 1 heading(ZindariUI.HeadingLevel.two)", "append 1 to 0", "text 1 title",
                "create 2 stack(ZindariUI.StackAxis.horizontal)", "append 2 to 0",
                "create 3 text", "append 3 to 2", "text 3 0",
                "create 4 text", "append 4 to 2", "text 4 1",
            ]
        )
        #expect(host.commits == 1)
    }

    @Test func eventUpdatesOnlyDependentNodes() {
        var bodyRuns = 0
        let mounter = Mounter(host: host)
        mounter.mount(Counter { bodyRuns += 1 })
        host.operations.removeAll()

        mounter.dispatch(.press, to: NodeID(rawValue: 6))
        #expect(host.operations == ["text 2 count 1", "text 3 positive true"])

        host.operations.removeAll()
        mounter.dispatch(.press, to: NodeID(rawValue: 6))
        #expect(host.operations == ["text 2 count 2"])
        #expect(bodyRuns == 1)
    }

    @Test func oneEventProducesOneCommit() {
        let mounter = Mounter(host: host)
        mounter.mount(Counter {})
        host.operations.removeAll()
        host.commits = 0
        mounter.dispatch(.press, to: NodeID(rawValue: 7))
        #expect(host.operations == ["text 2 count 1", "text 3 positive true", "text 4 other 1"])
        #expect(host.commits == 1)
    }

    @Test func unmountRemovesTopLevelNodesAndIgnoresLateEvents() {
        let mounter = Mounter(host: host)
        mounter.mount(Counter {})
        host.operations.removeAll()
        mounter.unmount()
        #expect(host.operations == ["remove 1"])
        mounter.dispatch(.press, to: NodeID(rawValue: 6))
        #expect(host.operations == ["remove 1"])
    }

    @Test func unknownNodeIsIgnored() {
        let mounter = Mounter(host: host)
        mounter.mount(Counter {})
        host.operations.removeAll()
        mounter.dispatch(.press, to: NodeID(rawValue: 999))
        #expect(host.operations.isEmpty)
    }
}
