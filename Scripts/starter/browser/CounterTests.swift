import Testing
import ZindariUI

@testable import Starter

/// Notes what a browser would show, and which nodes react to a press.
private final class Screen: RenderHost {
    private(set) var texts: [NodeID: String] = [:]
    private(set) var buttons: [NodeID] = []

    func create(_ node: NodeID, kind: NodeKind) {}
    func setText(_ text: String, of node: NodeID) { texts[node] = text }
    func setLabel(_ label: String, of node: NodeID) {}
    func setAddress(_ address: Address, of node: NodeID) {}
    func insert(_ node: NodeID, into parent: NodeID, before sibling: NodeID?) {}
    func listen(for event: EventKind, on node: NodeID) { buttons.append(node) }
    func remove(_ node: NodeID) {}
    func commit() {}
}

@Test func pressingTheButtonRaisesTheNumber() throws {
    let screen = Screen()
    let mounter = Mounter(host: screen)
    mounter.mount(Counter())
    defer { mounter.unmount() }
    #expect(screen.texts.values.contains("Pressed: 0"))

    mounter.dispatch(.press, to: try #require(screen.buttons.first))

    #expect(screen.texts.values.contains("Pressed: 1"))
}
