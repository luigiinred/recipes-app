import Foundation

/// How each shelf splits into groups. A shelf that isn't listed is automatic.
public struct ShelfGroups: Codable, Equatable, Sendable {
    public struct Choice: Codable, Equatable, Sendable {
        public var shelf: String
        /// False is one plain list, whatever the rest says.
        public var isGrouped: Bool
        public var isAutomatic: Bool
        /// The tags to group under, in order. Kept while they're not in use, for going back to them.
        public var tags: [String]
        private var unknownFields = UnknownFields()

        private enum CodingKeys: String, CodingKey { case shelf, isGrouped = "grouped", isAutomatic = "automatic", tags }

        init(shelf: String) {
            self.shelf = shelf
            isGrouped = true
            isAutomatic = true
            tags = []
        }

        public init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            shelf = try c.decode(String.self, forKey: .shelf)
            isGrouped = try c.decodeIfPresent(Bool.self, forKey: .isGrouped) ?? true
            isAutomatic = try c.decodeIfPresent(Bool.self, forKey: .isAutomatic) ?? false
            tags = try c.decodeIfPresent([String].self, forKey: .tags) ?? []
            unknownFields = try UnknownFields(from: decoder, configuration: CodingKeys.self)
        }

        public func encode(to encoder: Encoder) throws {
            var c = encoder.container(keyedBy: CodingKeys.self)
            try c.encode(shelf, forKey: .shelf)
            try c.encode(isGrouped, forKey: .isGrouped)
            try c.encode(isAutomatic, forKey: .isAutomatic)
            try c.encode(tags, forKey: .tags)
            try unknownFields.encode(to: encoder)
        }
    }

    public private(set) var shelves: [Choice] = []
    private var unknownFields = UnknownFields()

    private enum CodingKeys: CodingKey { case shelves }

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        shelves = try c.decodeIfPresent([Choice].self, forKey: .shelves) ?? []
        unknownFields = try UnknownFields(from: decoder, configuration: CodingKeys.self)
    }

    public func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(shelves, forKey: .shelves)
        try unknownFields.encode(to: encoder)
    }

    private func choice(for shelf: String) -> Choice? { shelves.first { Self.same($0.shelf, shelf) } }

    public func isGrouped(_ shelf: String) -> Bool { choice(for: shelf)?.isGrouped ?? true }

    /// The tags someone chose for `shelf`, none when it's one plain list, or nil while they're picked for it.
    public func chosen(for shelf: String) -> [String]? {
        choice(for: shelf).flatMap { !$0.isGrouped ? [] : $0.isAutomatic ? nil : $0.tags }
    }

    /// The last tags someone chose for `shelf`, in use or not.
    public func kept(for shelf: String) -> [String] { choice(for: shelf)?.tags ?? [] }

    /// Nil has them picked, and keeps the ones chosen before.
    public mutating func choose(_ tags: [String]?, for shelf: String) {
        change(shelf) {
            $0.isGrouped = true
            $0.isAutomatic = tags == nil
            if let tags { $0.tags = Self.distinct(tags, on: shelf) }
        }
    }

    /// One plain list and back, without touching which groups it has.
    public mutating func setGrouped(_ isGrouped: Bool, for shelf: String) { change(shelf) { $0.isGrouped = isGrouped } }

    private mutating func change(_ shelf: String, _ change: (inout Choice) -> Void) {
        if let index = shelves.firstIndex(where: { Self.same($0.shelf, shelf) }) { return change(&shelves[index]) }
        let untouched = Choice(shelf: CategoryTree.normalized(shelf))
        var choice = untouched
        change(&choice)
        if choice != untouched { shelves.append(choice) }
    }

    /// Follows a tag that was renamed, moved or joined to another. Two shelves that become one keep the choice of the one already there.
    public mutating func rename(_ path: String, to destination: String) {
        let kept = shelves.filter { !CategoryTree.tag($0.shelf, isIn: path) }.map(\.shelf)
        var seen: [String] = []
        shelves = shelves.compactMap { choice in
            var choice = choice
            let moved = CategoryTree.rename(choice.shelf, from: path, to: destination)
            if moved != choice.shelf, kept.contains(where: { Self.same($0, moved) }) { return nil }
            guard !seen.contains(where: { Self.same($0, moved) }) else { return nil }
            seen.append(moved)
            choice.shelf = moved
            choice.tags = Self.distinct(choice.tags.map { CategoryTree.rename($0, from: path, to: destination) }, on: moved)
            return choice
        }
    }

    private static func same(_ a: String, _ b: String) -> Bool {
        CategoryTree.normalized(a).caseInsensitiveCompare(CategoryTree.normalized(b)) == .orderedSame
    }

    /// The shelf itself can't be one of its groups.
    private static func distinct(_ tags: [String], on shelf: String) -> [String] {
        var seen: [String] = [shelf]
        return tags.map(CategoryTree.normalized).filter { tag in
            guard !tag.isEmpty, !seen.contains(where: { same($0, tag) }) else { return false }
            seen.append(tag)
            return true
        }
    }
}

/// Every shelf's groups, one file in the library folder so iCloud shares it across devices.
public struct ShelfGroupStore: Sendable {
    public let url: URL

    public init(url: URL) { self.url = url }

    /// Everything automatic when there's no file or it can't be understood. Throws when it's there but can't be read,
    /// or is still to come from iCloud, which it asks for instead of holding up the recipes.
    public func load() throws -> ShelfGroups {
        guard FileIO.exists(url) else { return ShelfGroups() }
        if FileIO.startDownloadIfNotLocal(url) { throw CocoaError(.ubiquitousFileUnavailable) }
        let data = try FileIO.read(url)
        return (try? JSONDecoder().decode(ShelfGroups.self, from: data)) ?? ShelfGroups()
    }

    /// Changes what's on disk, so a choice another device made for another shelf stays.
    /// A damaged file is left as it is unless `replacesDamaged`.
    public func update(replacesDamaged: Bool = false, _ change: (inout ShelfGroups) -> Void) throws {
        var groups = ShelfGroups()
        if FileIO.exists(url) {
            let data = try FileIO.read(url)
            if let read = try? JSONDecoder().decode(ShelfGroups.self, from: data) { groups = read } else if !replacesDamaged { return }
        }
        let before = groups
        change(&groups)
        if groups != before { try FileIO.write(try RecipeCoding.makeEncoder().encode(groups), to: url) }
    }
}
