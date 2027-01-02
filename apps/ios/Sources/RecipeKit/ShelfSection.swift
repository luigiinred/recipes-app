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
