/// Identifies a node shared by the mounter and a host. The mounter allocates identifiers, so creating
/// a node never needs an answer from the platform.
public struct NodeID: Hashable, Sendable {
    public static let root = NodeID(rawValue: 0)
    public let rawValue: UInt32

    public init(rawValue: UInt32) {
        self.rawValue = rawValue
    }
}

public enum NodeKind: Equatable, Sendable {
    case text
    case heading(HeadingLevel)
    case button
    case textField
    case link
    case stack(StackAxis)
    /// Marks a position among siblings. Hosts show nothing for it and give it no space.
    case anchor
}

public enum EventKind: UInt8, Equatable, Sendable {
    case press = 1
    case input = 2
}

/// The contract a platform implements to display Zindari elements.
///
/// Hosts may buffer operations until `commit()`, which ends each mount, event and unmount.
public protocol RenderHost: AnyObject {
    func create(_ node: NodeID, kind: NodeKind)
    /// Sets displayed text, or the content of a text field. `text` is untrusted. Hosts must display it literally
    /// and never interpret it as markup.
    func setText(_ text: String, of node: NodeID)
    /// Describes a node that has no visible text of its own, such as a text field. Untrusted, like text.
    func setLabel(_ label: String, of node: NodeID)
    /// Sets where a link leads.
    func setAddress(_ address: Address, of node: NodeID)
    /// Places a node before `sibling`, or last if it is `nil`. A node that already has a place moves.
    func insert(_ node: NodeID, into parent: NodeID, before sibling: NodeID?)
    func listen(for event: EventKind, on node: NodeID)
    /// Removes a node together with everything inside it.
    func remove(_ node: NodeID)
    func commit()
}
