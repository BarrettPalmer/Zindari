import Testing
import ZindariUI

@testable import ZindariWeb

@Suite struct CommandBufferTests {
    @Test func encodesEveryOperation() {
        var buffer = CommandBuffer()
        let node = NodeID(rawValue: 0x0102_0304)
        buffer.create(node, kind: .button)
        buffer.setText("é", of: node)
        buffer.insert(node, into: .root, before: nil)
        buffer.listen(for: .press, on: node)
        buffer.remove(node)
        buffer.insert(node, into: .root, before: NodeID(rawValue: 9))
        buffer.setLabel("a", of: node)
        buffer.setAddress(Address(segments: ["b"]), of: node)
        let identifier: [UInt8] = [4, 3, 2, 1]
        var expected: [UInt8] = [3]
        expected += [1] + identifier + [8]
        expected += [2] + identifier + [2, 0, 0, 0, 0xC3, 0xA9]
        expected += [3] + identifier + [0, 0, 0, 0]
        expected += [4] + identifier + [1]
        expected += [5] + identifier
        expected += [6] + identifier + [0, 0, 0, 0, 9, 0, 0, 0]
        expected += [7] + identifier + [1, 0, 0, 0, 0x61]
        expected += [8] + identifier + [2, 0, 0, 0, 0x2F, 0x62]
        #expect(buffer.bytes == expected)
    }

    @Test func nodeKindsHaveStableUniqueCodes() {
        let kinds: [NodeKind] = [
            .heading(.one), .heading(.two), .heading(.three), .heading(.four), .heading(.five),
            .heading(.six), .text, .button, .stack(.vertical), .stack(.horizontal),
            .anchor, .textField, .link,
        ]
        let codes = kinds.map { kind in
            var buffer = CommandBuffer()
            buffer.create(.root, kind: kind)
            return buffer.bytes.last
        }
        #expect(codes == Array(1...13))
    }
}

@Suite struct WebHostTests {
    @Test func sendsOneBatchPerCommitAndSkipsEmptyOnes() {
        var batches: [[UInt8]] = []
        let host = WebHost { batches.append($0) }
        host.commit()
        host.remove(NodeID(rawValue: 1))
        host.remove(NodeID(rawValue: 2))
        host.commit()
        host.commit()
        #expect(batches == [[3, 5, 1, 0, 0, 0, 5, 2, 0, 0, 0]])
    }
}
