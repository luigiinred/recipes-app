import Foundation

/// A run of a shelf's recipes under one heading.
public struct ShelfSection: Identifiable, Equatable, Sendable {
    public let id: String
    /// Nil where the recipes need no heading.
    public let title: String?
    public let recipes: [Recipe]

    public init(id: String, title: String? = nil, recipes: [Recipe]) {
        self.id = id
        self.title = title
        self.recipes = recipes
    }

    /// Newest first under the month they were added, with the year once it isn't this one.
    public static func months(_ recipes: [Recipe], now: Date = Date(), calendar: Calendar = .current, locale: Locale = .current) -> [ShelfSection] {
        let months = Dictionary(grouping: recipes) { calendar.dateInterval(of: .month, for: $0.createdAt)?.start ?? $0.createdAt }
        let plain = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).month(.wide)
        return months.sorted { $0.key > $1.key }.map { month, recipes in
            let isThisYear = calendar.isDate(month, equalTo: now, toGranularity: .year)
            return ShelfSection(id: "month-\(Int(month.timeIntervalSince1970))", title: month.formatted(isThisYear ? plain : plain.year()),
                                recipes: recipes.sorted { $0.createdAt > $1.createdAt })
        }
    }

    /// By name under their first letters, with "#" last for names that don't start with one.
    public static func letters(_ recipes: [Recipe]) -> [ShelfSection] {
        Dictionary(grouping: recipes) { letter(of: $0.title) }
            .sorted { a, b in (a.key == "#") != (b.key == "#") ? b.key == "#" : a.key.localizedStandardCompare(b.key) == .orderedAscending }
            .map { letter, recipes in
                ShelfSection(id: "letter-\(letter)", title: letter, recipes: recipes.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending })
            }
    }

    static func letter(of title: String) -> String {
        guard let first = title.first(where: { $0.isLetter || $0.isNumber }), first.isLetter else { return "#" }
        let plain = String(first).folding(options: [.diacriticInsensitive, .widthInsensitive], locale: nil).uppercased()
        return String(plain.prefix(1))
    }

    /// Last opened first, then the ones never opened, newest first, under `rest`.
    public static func viewed(_ recipes: [Recipe], opened: RecentlyOpened, rest: String) -> [ShelfSection] {
        let places = Dictionary(opened.ids.enumerated().map { ($1, $0) }, uniquingKeysWith: { first, _ in first })
        return split(recipes.sorted { a, b in
            let (first, second) = (places[a.id] ?? .max, places[b.id] ?? .max)
            return first == second ? a.createdAt > b.createdAt : first < second
        }, rest: rest) { places[$0.id] != nil }
    }

    /// Keeps the order, with the recipes that have no answer last under their own heading.
    public static func split(_ recipes: [Recipe], rest: String, known: (Recipe) -> Bool) -> [ShelfSection] {
        [ShelfSection(id: "known", recipes: recipes.filter(known)), ShelfSection(id: "rest", title: rest, recipes: recipes.filter { !known($0) })]
            .filter { !$0.recipes.isEmpty }
    }
}

// MARK: Groups

public extension ShelfSection {
    /// `recipes`, in the order they come, under the first of `tags` each one has, then everything else. One group with every recipe needs no heading.
    static func groups(_ recipes: [Recipe], under tags: [String], rest: String) -> [ShelfSection] {
        let taken = ShelfGrouping.assign(recipes, to: tags)
        let names = tags.map { CategoryTree.components($0).last ?? $0 }
        var sections = tags.enumerated().compactMap { index, tag -> ShelfSection? in
            let mine = zip(recipes, taken).filter { $0.1 == index }.map(\.0)
            guard !mine.isEmpty else { return nil }
            let isShared = names.filter { $0.caseInsensitiveCompare(names[index]) == .orderedSame }.count > 1
            return ShelfSection(id: "group-\(tag.lowercased())", title: isShared ? CategoryTree.displayName(tag) : names[index], recipes: mine)
        }
        guard !sections.isEmpty else { return recipes.isEmpty ? [] : [ShelfSection(id: "all", recipes: recipes)] }
        let others = zip(recipes, taken).filter { $0.1 == nil }.map(\.0)
        if !others.isEmpty { sections.append(ShelfSection(id: "others", title: rest, recipes: others)) }
        return sections.count == 1 ? [ShelfSection(id: "all", recipes: recipes)] : sections
    }
}

public enum ShelfGrouping {
    static let fewestRecipes = 8
    static let smallestGroup = 3
    static let mostGroups = 6
    static let largestShare = 0.8

    /// A tag a shelf could group by, and how many of its recipes have it.
    public struct Candidate: Equatable, Sendable {
        public let tag: String
        public let count: Int
    }

    static func assign(_ recipes: [Recipe], to tags: [String]) -> [Int?] {
        recipes.map { recipe in tags.firstIndex { tag in recipe.tags.contains { CategoryTree.tag($0, isIn: tag) } } }
    }

    /// The other tags on a shelf's recipes, nested ones and the tags over them included, most used first.
    public static func candidates(_ recipes: [Recipe], on shelf: String) -> [Candidate] {
        var counts: [String: (name: String, count: Int)] = [:]
        for recipe in recipes {
            var mine: [String: String] = [:]
            for tag in recipe.tags {
                let parts = CategoryTree.components(tag)
                for depth in parts.indices {
                    let path = parts[...depth].joined(separator: String(CategoryTree.separator))
                    if !CategoryTree.tag(shelf, isIn: path) { mine[path.lowercased()] = path }
                }
            }
            for (key, name) in mine { counts[key] = (counts[key]?.name ?? name, (counts[key]?.count ?? 0) + 1) }
        }
        return counts.values.map { Candidate(tag: $0.name, count: $0.count) }
            .sorted { $0.count == $1.count ? $0.tag.localizedStandardCompare($1.tag) == .orderedAscending : $0.count > $1.count }
    }

    /// The groups a shelf gets until someone picks: some of `shelves`, in their order. None when they wouldn't help, which is a short shelf,
    /// one with sections of its own, or one where nearly everything would land together.
    public static func automatic(_ recipes: [Recipe], on shelf: String, shelves: [String]) -> [String] {
        guard recipes.count >= fewestRecipes,
              !recipes.contains(where: { $0.tags.contains { CategoryTree.tag($0, isIn: shelf) && CategoryTree.components($0).count > CategoryTree.components(shelf).count } })
        else { return [] }
        let most = Int(Double(recipes.count) * largestShare)
        let usable = Dictionary(candidates(recipes, on: shelf).map { ($0.tag.lowercased(), $0.count) }, uniquingKeysWith: max)
        let pool = shelves.filter { (smallestGroup...max(most, smallestGroup)).contains(usable[$0.lowercased()] ?? 0) }

        var picked: Set<Int> = [], left = recipes
        while picked.count < mostGroups {
            let gains = pool.indices.filter { !picked.contains($0) }.map { index in (index, assign(left, to: [pool[index]]).filter { $0 != nil }.count) }
            guard let best = gains.max(by: { $0.1 == $1.1 ? $0.0 > $1.0 : $0.1 < $1.1 }), best.1 >= smallestGroup else { break }
            picked.insert(best.0)
            left = zip(left, assign(left, to: [pool[best.0]])).filter { $0.1 == nil }.map(\.0)
        }

        // In the shelves' order an early tag can take a later one's recipes, so groups left too small go and the rest are counted again.
        var groups = pool.indices.filter(picked.contains).map { pool[$0] }
        while true {
            let taken = assign(recipes, to: groups)
            let sizes = groups.indices.map { index in taken.filter { $0 == index }.count }
            if let small = sizes.indices.first(where: { sizes[$0] < smallestGroup }) { groups.remove(at: small); continue }
            let others = recipes.count - sizes.reduce(0, +)
            return groups.count > 1 && max(sizes.max() ?? 0, others) <= most ? groups : []
        }
    }
}
