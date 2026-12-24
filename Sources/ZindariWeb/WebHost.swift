import ZindariUI

/// Buffers render operations and hands each batch to `send`, which borrows the bytes.
final class WebHost: RenderHost {
    private var commands = CommandBuffer()
    private let send: ([UInt8]) -> Void

    init(send: @escaping ([UInt8]) -> Void) {
        self.send = send
    }

    func create(_ node: NodeID, kind: NodeKind) {
        commands.create(node, kind: kind)
    }

    func setText(_ text: String, of node: NodeID) {
        commands.setText(text, of: node)
    }

    func setLabel(_ label: String, of node: NodeID) {
        commands.setLabel(label, of: node)
    }

    func setAddress(_ address: Address, of node: NodeID) {
        commands.setAddress(address, of: node)
    }

    func insert(_ node: NodeID, into parent: NodeID, before sibling: NodeID?) {
        commands.insert(node, into: parent, before: sibling)
    }

    func listen(for event: EventKind, on node: NodeID) {
        commands.listen(for: event, on: node)
    }

    func remove(_ node: NodeID) {
        commands.remove(node)
    }

    func commit() {
        guard !commands.isEmpty else { return }
        send(commands.bytes)
        commands.removeAll()
    }
}
