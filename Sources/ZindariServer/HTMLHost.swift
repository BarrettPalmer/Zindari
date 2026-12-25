import ZindariUI

/// Builds HTML from a mounted component. Every node carries its number, by which `Runtime/hydration.js` finds it again.
/// Dynamic positions become comments, because HTML cannot express an empty text node.
final class HTMLHost: RenderHost {
    private struct Node {
        let kind: NodeKind
        var text = ""
        var label = ""
        var address = ""
        var parent: NodeID?
        var children: [NodeID] = []
    }

    private var nodes: [NodeID: Node] = [.root: Node(kind: .stack(.vertical))]

    var html: String {
        var output = ""
        for child in nodes[.root]?.children ?? [] { write(child, to: &output) }
        return output
    }

    func create(_ node: NodeID, kind: NodeKind) { nodes[node] = Node(kind: kind) }
    func setText(_ text: String, of node: NodeID) { nodes[node]?.text = text }
    func setLabel(_ label: String, of node: NodeID) { nodes[node]?.label = label }
    func setAddress(_ address: Address, of node: NodeID) { nodes[node]?.address = address.path }
    func listen(for event: EventKind, on node: NodeID) {}
    func commit() {}

    func insert(_ node: NodeID, into parent: NodeID, before sibling: NodeID?) {
        detach(node)
        let siblings = nodes[parent]?.children ?? []
        // Rows are usually added at the end, so searching from there is fast.
        let position = sibling.flatMap { siblings.lastIndex(of: $0) } ?? siblings.count
        nodes[parent]?.children.insert(node, at: position)
        nodes[node]?.parent = parent
    }

    func remove(_ node: NodeID) {
        detach(node)
        for child in nodes[node]?.children ?? [] { remove(child) }
        nodes[node] = nil
    }

    private func detach(_ node: NodeID) {
        guard let parent = nodes[node]?.parent else { return }
        nodes[parent]?.children.removeAll { $0 == node }
        nodes[node]?.parent = nil
    }

    private func write(_ id: NodeID, to output: inout String) {
        guard let node = nodes[id] else { return }
        let mark = "data-z=\"\(id.rawValue)\""
        switch node.kind {
        case .heading(let level):
            output += "<h\(level.rawValue) \(mark)>\(escapeHTML(node.text))</h\(level.rawValue)>"
        case .text:
            output += "<p \(mark)>\(escapeHTML(node.text))</p>"
        case .button:
            output += "<button type=\"button\" \(mark)>\(escapeHTML(node.text))</button>"
        case .link:
            output += "<a \(mark) href=\"\(escapeHTML(node.address))\">\(escapeHTML(node.text))</a>"
        case .textField:
            let label = escapeHTML(node.label)
            output += "<input type=\"text\" \(mark) aria-label=\"\(label)\" placeholder=\"\(label)\""
            output += " value=\"\(escapeHTML(node.text))\">"
        case .stack(let axis):
            output += "<div class=\"\(axis == .vertical ? "zindari-vstack" : "zindari-hstack")\" \(mark)>"
            for child in node.children { write(child, to: &output) }
            output += "</div>"
        case .anchor:
            output += "<!--z\(id.rawValue)-->"
        }
    }
}

/// Makes text safe between tags and inside quoted attributes.
func escapeHTML(_ text: String) -> String {
    var output = ""
    for scalar in text.unicodeScalars {
        switch scalar {
        case "&": output += "&amp;"
        case "<": output += "&lt;"
        case ">": output += "&gt;"
        case "\"": output += "&quot;"
        // Browsers turn a plain carriage return into a line feed.
        case "\r": output += "&#13;"
        default: output.unicodeScalars.append(scalar)
        }
    }
    return output
}
