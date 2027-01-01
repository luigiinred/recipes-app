import Foundation

/// A recipe's tags while it's being put on shelves. Nothing it doesn't touch changes, down to spelling and order.
public struct RecipeFiling: Equatable, Sendable {
    public private(set) var tags: [String]
    private let original: [String]

    public init(_ tags: [String]) {
        self.tags = tags
        original = tags
    }

    public func contains(_ path: String) -> Bool { tags.contains { CategoryTree.tag($0, isIn: path) } }

    public func differs(from other: [String]) -> Bool { Set(tags) != Set(other) }

    /// Files the recipe under `path`, or takes it out of there and everything beneath.
    public mutating func toggle(_ path: String) {
        if contains(path) { remove(path) } else { add(path) }
    }

    private mutating func add(_ path: String) {
        let before = original.filter { CategoryTree.tag($0, isIn: path) }
        let new = before.isEmpty ? [CategoryTree.normalized(path)] : before
        // A shelf picked just now gives way to its section; one the recipe arrived with stays.
        if let shelf = tags.firstIndex(where: { CategoryTree.tag(path, isIn: $0) && !original.contains($0) }) {
            tags.replaceSubrange(shelf...shelf, with: new)
        } else {
            tags += new
        }
    }

    private mutating func remove(_ path: String) {
        guard let index = tags.firstIndex(where: { CategoryTree.tag($0, isIn: path) }) else { return }
        tags.removeAll { CategoryTree.tag($0, isIn: path) }
        if let parent = CategoryTree.parent(of: path), !contains(parent) { tags.insert(parent, at: min(index, tags.count)) }
    }

    /// Each shelf the recipe is on with the sections it's in there, leaving out what `isFact` says is a fact.
    public func places(isFact: (String) -> Bool = { _ in false }) -> [(shelf: String, sections: [String])] {
        var places: [(shelf: String, sections: [String])] = []
        for parts in tags.map(CategoryTree.components) {
            guard let shelf = parts.first, parts.count > 1 || !isFact(shelf) else { continue }
            let section = parts.dropFirst().joined(separator: " › ")
            let index = places.firstIndex { $0.shelf.caseInsensitiveCompare(shelf) == .orderedSame } ?? places.count
            if index == places.count { places.append((shelf, [])) }
            if !section.isEmpty { places[index].sections.append(section) }
        }
        return places
    }
}
