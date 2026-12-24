/// The nodes that a piece of content placed directly in its parent, in order.
final class Fragment {
    enum Part {
        case node(NodeID)
        case region(Region)
    }

    var parts: [Part] = []

    var nodes: [NodeID] {
        parts.flatMap { part -> [NodeID] in
            switch part {
            case .node(let node): [node]
            case .region(let region): region.rows.flatMap { $0.fragment.nodes } + [region.anchor]
            }
        }
    }

    var firstNode: NodeID? {
        guard let part = parts.first else { return nil }
        switch part {
        case .node(let node): return node
        case .region(let region):
            for row in region.rows {
                if let node = row.fragment.firstNode { return node }
            }
            return region.anchor
        }
    }
}

/// Dynamic content that is currently shown. Its rows sit directly before `anchor`.
final class Region {
    struct Row {
        let key: Int
        let scope: Scope
        let fragment: Fragment
    }

    let parent: NodeID
    let anchor: NodeID
    var rows: [Row] = []

    init(parent: NodeID, anchor: NodeID) {
        self.parent = parent
        self.anchor = anchor
    }
}

/// Finds a longest increasing subsequence and marks its members.
///
/// Rows at these positions can stay where they are while the others move around them. Fewer moves means less work,
/// and a row that stays keeps its focus and scroll position.
func longestIncreasingSubsequence(of values: [Int]) -> [Bool] {
    var tails: [Int] = []
    var previous = [Int](repeating: -1, count: values.count)
    for (index, value) in values.enumerated() {
        var low = 0
        var high = tails.count
        while low < high {
            let middle = (low + high) / 2
            if values[tails[middle]] < value { low = middle + 1 } else { high = middle }
        }
        if low > 0 { previous[index] = tails[low - 1] }
        if low == tails.count { tails.append(index) } else { tails[low] = index }
    }
    var isMember = [Bool](repeating: false, count: values.count)
    var index = tails.last ?? -1
    while index >= 0 {
        isMember[index] = true
        index = previous[index]
    }
    return isMember
}
