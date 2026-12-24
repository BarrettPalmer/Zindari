import ZindariUI

/// Encodes render operations into one byte buffer, so a whole update crosses the WebAssembly boundary
/// in a single call.
///
/// `Runtime/zindari-runtime.js` decodes this format. Change both together and raise `formatVersion`.
/// Integers are little endian.
struct CommandBuffer {
    static let formatVersion: UInt8 = 3

    private enum Opcode: UInt8 {
        case create = 1
        case setText = 2
        case append = 3
        case listen = 4
        case remove = 5
        case insertBefore = 6
        case setLabel = 7
        case setAddress = 8
    }

    private(set) var bytes: [UInt8] = [formatVersion]

    var isEmpty: Bool { bytes.count == 1 }

    mutating func removeAll() {
        bytes.removeAll(keepingCapacity: true)
        bytes.append(Self.formatVersion)
    }

    mutating func create(_ node: NodeID, kind: NodeKind) {
        begin(.create, node)
        bytes.append(code(for: kind))
    }

    mutating func setText(_ text: String, of node: NodeID) {
        begin(.setText, node)
        write(text)
    }

    mutating func setLabel(_ label: String, of node: NodeID) {
        begin(.setLabel, node)
        write(label)
    }

    mutating func setAddress(_ address: Address, of node: NodeID) {
        begin(.setAddress, node)
        write(address.path)
    }

    mutating func insert(_ node: NodeID, into parent: NodeID, before sibling: NodeID?) {
        begin(sibling == nil ? .append : .insertBefore, node)
        write(parent.rawValue)
        if let sibling { write(sibling.rawValue) }
    }

    mutating func listen(for event: EventKind, on node: NodeID) {
        begin(.listen, node)
        bytes.append(event.rawValue)
    }

    mutating func remove(_ node: NodeID) {
        begin(.remove, node)
    }

    private mutating func begin(_ opcode: Opcode, _ node: NodeID) {
        bytes.append(opcode.rawValue)
        write(node.rawValue)
    }

    private mutating func write(_ value: UInt32) {
        for shift: UInt32 in [0, 8, 16, 24] {
            bytes.append(UInt8(truncatingIfNeeded: value >> shift))
        }
    }

    private mutating func write(_ text: String) {
        let utf8 = text.utf8
        write(UInt32(utf8.count))
        bytes.append(contentsOf: utf8)
    }

    private func code(for kind: NodeKind) -> UInt8 {
        switch kind {
        case .heading(let level): level.rawValue
        case .text: 7
        case .button: 8
        case .stack(.vertical): 9
        case .stack(.horizontal): 10
        case .anchor: 11
        case .textField: 12
        case .link: 13
        }
    }
}
