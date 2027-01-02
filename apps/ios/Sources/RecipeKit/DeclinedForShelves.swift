import Foundation

/// The recipes a cook said don't belong on a shelf, so they aren't offered for it again.
public struct DeclinedForShelves: RawRepresentable, Equatable, Sendable {
    /// By lowercased path.
    private var recipes: [String: Set<UUID>] = [:]

    public init() {}

    public init(rawValue: String) {
        guard let saved = try? JSONDecoder().decode([String: [UUID]].self, from: Data(rawValue.utf8)) else { return }
        recipes = saved.mapValues(Set.init)
    }

    public var rawValue: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let lists = recipes.mapValues { $0.sorted { $0.uuidString < $1.uuidString } }
        return (try? encoder.encode(lists)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    public subscript(shelf: String) -> Set<UUID> { recipes[Self.key(shelf)] ?? [] }

    public mutating func decline(_ ids: some Sequence<UUID>, for shelf: String) {
        recipes[Self.key(shelf), default: []].formUnion(ids)
    }

    public mutating func restore(_ ids: some Sequence<UUID>, for shelf: String) {
        recipes[Self.key(shelf)]?.subtract(ids)
        recipes = recipes.filter { !$0.value.isEmpty }
    }

    /// Follows a renamed shelf and everything in it.
    public mutating func rename(_ path: String, to new: String) {
        recipes = Dictionary(recipes.map { (CategoryTree.rename($0.key, from: Self.key(path), to: Self.key(new)), $0.value) }) { $0.union($1) }
    }

    private static func key(_ path: String) -> String { CategoryTree.normalized(path).lowercased() }
}
