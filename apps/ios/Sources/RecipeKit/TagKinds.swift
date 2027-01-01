import Foundation

/// Tells shelves, where a cook puts recipes, from facts about them. Worked out from names, with the cook's overrides on top.
public struct TagKinds: RawRepresentable, Equatable, Sendable {
    private var shelves: Set<String> = []
    private var facts: Set<String> = []

    public init() {}

    public init(rawValue: String) {
        for line in rawValue.split(separator: "\n") {
            if line.hasPrefix("fact:") { facts.insert(String(line.dropFirst(5))) }
            if line.hasPrefix("shelf:") { shelves.insert(String(line.dropFirst(6))) }
        }
    }

    public var rawValue: String {
        (facts.sorted().map { "fact:\($0)" } + shelves.sorted().map { "shelf:\($0)" }).joined(separator: "\n")
    }

    /// For a top-level tag. One with tags nested in it is always a shelf.
    public func isFact(_ node: CategoryNode) -> Bool {
        guard node.children.isEmpty else { return false }
        let name = node.name.lowercased()
        return facts.contains(name) || (!shelves.contains(name) && RecipeTags.isFactName(name))
    }

    public mutating func show(_ name: String, asFact: Bool) {
        let key = name.lowercased()
        facts.remove(key)
        shelves.remove(key)
        guard RecipeTags.isFactName(key) != asFact else { return }
        if asFact { facts.insert(key) } else { shelves.insert(key) }
    }

    /// A renamed shelf stays a shelf and a fact a fact, whatever the new name sounds like.
    public mutating func rename(_ node: CategoryNode, to new: String) {
        let wasFact = isFact(node)
        facts.remove(node.name.lowercased())
        shelves.remove(node.name.lowercased())
        show(new, asFact: wasFact)
    }

    public func shelves(in tree: [CategoryNode]) -> [CategoryNode] { tree.filter { !isFact($0) } }

    /// The facts to offer, built-in names first. One kept as a shelf isn't offered.
    public func factNames(in tree: [CategoryNode]) -> [String] {
        let kept = Set(shelves(in: tree).compactMap { RecipeTags.factName($0.name) })
        let own = tree.filter { isFact($0) && !RecipeTags.isFactName($0.name) }.map(\.name)
        return RecipeTags.factNames.filter { !kept.contains($0) } + own
    }
}
