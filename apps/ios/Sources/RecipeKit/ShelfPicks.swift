import Foundation

/// What each shelf has suggested this time through, so nothing comes up twice until all of it has.
public struct ShelfPicks: RawRepresentable, Equatable, Sendable {
    /// Below this, a look at the list answers faster.
    public static let fewestRecipes = 6
    static let smallestDraw = 3
    static let lately: TimeInterval = 14 * 86_400

    /// By lowercased path.
    private var shown: [String: Set<UUID>] = [:]

    public init() {}

    public init(rawValue: String) {
        guard let saved = try? JSONDecoder().decode([String: [UUID]].self, from: Data(rawValue.utf8)) else { return }
        shown = saved.mapValues(Set.init)
    }

    public var rawValue: String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let lists = shown.mapValues { $0.sorted { $0.uuidString < $1.uuidString } }
        return (try? encoder.encode(lists)).map { String(decoding: $0, as: UTF8.self) } ?? ""
    }

    /// Any of the third left longest since they were opened, or since they were added if they never were. `current` never comes straight back.
    /// Anything opened in the last two weeks sits out while there are enough others.
    public mutating func next(on shelf: String, from recipes: [Recipe], opened: RecentlyOpened, now: Date = Date(), current: UUID? = nil, using random: inout some RandomNumberGenerator) -> UUID? {
        let key = CategoryTree.normalized(shelf).lowercased(), recent = now.addingTimeInterval(-Self.lately)
        var seen = (shown[key] ?? []).intersection(recipes.map(\.id))
        let rested = recipes.filter { opened.dates[$0.id].map { $0 < recent } ?? true }
        let pool = (rested.count >= Self.smallestDraw ? rested : recipes).filter { $0.id != current }
        var left = pool.filter { !seen.contains($0.id) }
        if left.isEmpty {
            seen.subtract(pool.map(\.id))
            left = pool
        }
        let quietest = left.map { (id: $0.id, since: opened.dates[$0.id] ?? $0.createdAt) }.sorted { $0.since < $1.since }
        guard let picked = quietest.prefix(max(Self.smallestDraw, left.count / 3)).randomElement(using: &random)?.id else { return nil }
        shown[key] = seen.union([picked])
        return picked
    }
}
