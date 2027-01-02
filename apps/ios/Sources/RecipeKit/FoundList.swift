import Foundation

/// Search results in the order they're shown: new answers only ever join the end, and one address shows once.
public struct FoundList<Item> {
    public private(set) var items: [Item] = []
    private var keys: Set<String> = []

    public init() {}

    /// Adds what isn't already listed. An item with no key is always new.
    public mutating func append(_ new: [Item], key: (Item) -> String?) {
        for item in new {
            if let key = key(item), !keys.insert(key).inserted { continue }
            items.append(item)
        }
    }
}

/// Collects slow answers so they land together, when all are in or when time is up, rather than one by one.
public struct AnswerBatch<Source: Hashable, Item> {
    private let order: [Source]
    private var held: [Source: [Item]] = [:]
    private var waiting: Set<Source>
    private var isOpen = false

    public init(_ order: [Source]) {
        self.order = order
        waiting = Set(order)
    }

    public var isWaiting: Bool { !waiting.isEmpty }

    /// The items to show for this answer: nothing while others are still out, then everything held, in order.
    public mutating func answer(_ source: Source, with items: [Item]) -> [Item] {
        guard waiting.remove(source) != nil else { return [] }
        if isOpen { return items }
        held[source] = items
        return waiting.isEmpty ? release() : []
    }

    /// Time is up: shows what has come, and later answers go straight through.
    public mutating func release() -> [Item] {
        isOpen = true
        defer { held = [:] }
        return order.flatMap { held[$0] ?? [] }
    }
}
