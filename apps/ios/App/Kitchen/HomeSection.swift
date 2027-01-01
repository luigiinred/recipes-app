import RecipeKit
import SwiftUI

/// A part of the Kitchen, in its usual order. Edit Kitchen orders them and hides any.
enum HomeSection: String, CaseIterable, Identifiable {
    case today
    case groceriesPage = "page.groceries", discoverPage = "page.feeds", planPage = "page.plan",
         recipesPage = "page.recipes", drinksPage = "page.drinks"
    case week, upNext, recent, favorites, tags, discover, feeds, drinks, recipes

    var isPage: Bool { rawValue.hasPrefix("page.") }

    /// The tab a page tile stood for before the Kitchen held them, so its old visibility carries over.
    var tab: TabItem? {
        switch self {
        case .discoverPage: .feeds
        case .planPage: .plan
        case .groceriesPage: .groceries
        case .recipesPage: .recipes
        default: nil
        }
    }

    var route: RecipesRoute? {
        switch self {
        case .discoverPage: .feeds
        case .planPage: .plan
        case .groceriesPage: .groceries
        case .recipesPage: .allRecipes
        case .drinksPage: .drinks
        default: nil
        }
    }

    var needsDrinks: Bool { self == .drinks || self == .drinksPage }

    /// Short lists that sit side by side where there's room. A row that scrolls sideways needs the full width.
    var canPair: Bool { self == .upNext || self == .favorites }

    var id: Self { self }

    var title: String {
        switch self {
        case .today: "Highlights"
        case .week: "Week"
        case .discoverPage: "Discover"
        case .planPage: "Plan"
        case .groceriesPage: "Groceries"
        case .recipesPage: "All Recipes"
        case .drinksPage: "Drinks"
        case .upNext: "Up Next"
        case .recent: "Recently Viewed"
        case .favorites: "Favorites"
        case .tags: "Shelves"
        case .discover: "Shared Recipes"
        case .feeds: "Feeds"
        case .drinks: "Favorite Drinks"
        case .recipes: "Recipes"
        }
    }

    var symbol: String {
        switch self {
        case .today: "sun.max"
        case .week: "calendar.day.timeline.left"
        case .discoverPage: "safari"
        case .planPage: "calendar"
        case .groceriesPage: "checklist"
        case .recipesPage: "book.closed"
        case .drinksPage: "wineglass"
        case .upNext: "text.line.first.and.arrowtriangle.forward"
        case .recent: "clock.arrow.circlepath"
        case .favorites: "heart"
        case .tags: "tag"
        case .discover: "binoculars"
        case .feeds: "dot.radiowaves.up.forward"
        case .drinks: "wineglass"
        case .recipes: "books.vertical"
        }
    }

    var isOnByDefault: Bool { self != .discover }

    private static func parse(_ raw: String) -> [HomeSection] {
        raw.split(separator: ",").compactMap { HomeSection(rawValue: String($0)) }
    }

    static var savedTabs: [TabItem] { AppSettings.tabs(UserDefaults.standard.string(forKey: AppSettings.Key.tabOrder) ?? "") }

    /// Every section in its saved order; ones the saved order doesn't list follow the section they usually follow.
    static func order(_ raw: String, tabs: [TabItem] = savedTabs) -> [HomeSection] {
        let saved = parse(raw)
        if saved.isEmpty { return allCases }
        if !saved.contains(.week) { return BeforeWeek.order(saved, tabs: tabs) }
        return filling(saved, from: allCases)
    }

    /// Sections the saved order doesn't list keep their usual visibility; a page keeps its old tab's.
    static func hidden(_ raw: String, order orderRaw: String, tabs: [TabItem] = savedTabs,
                       recentStartsOff: Bool = UserDefaults.standard.bool(forKey: AppSettings.Key.recentlyViewedStartsOff)) -> Set<HomeSection> {
        let saved = parse(orderRaw)
        let hidden = saved.contains(.week) ? Set(parse(raw)).union(allCases.filter { !saved.contains($0) && !$0.isOnByDefault })
            : BeforeWeek.hidden(parse(raw), order: saved, tabs: tabs)
        return recentStartsOff && !saved.contains(.recent) ? hidden.union([.recent]) : hidden
    }

    /// What's off at the top. Only sections someone hid count, not ones that start off.
    static func highlightsOff(_ saved: String?, hidden raw: String) -> Set<Highlights.Kind> {
        Highlights.off(saved: saved, hiddenSections: Set(parse(raw).map(\.rawValue)))
    }

    /// What to save for the top before the hidden sections are first rewritten, as they'd then list ones that start off too.
    static func keptHighlights(_ saved: String?, hidden raw: String) -> String {
        saved ?? Highlights.saved(Highlights.off(saved: nil, hiddenSections: Set(parse(raw).filter { $0 != .today }.map(\.rawValue))))
    }

    private static func filling(_ saved: [HomeSection], from usual: [HomeSection]) -> [HomeSection] {
        var order = saved
        for section in usual where !order.contains(section) {
            let previous = usual.prefix { $0 != section }.last { order.contains($0) }
            order.insert(section, at: previous.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
        }
        return order
    }

    /// Setups saved before the week was a section. They're read as the Kitchen they make now, and only written once someone edits.
    private enum BeforeWeek {
        static let usual: [HomeSection] = [.discoverPage, .planPage, .groceriesPage, .recipesPage, .drinksPage,
                                           .today, .upNext, .recent, .favorites, .tags, .discover, .feeds, .drinks, .recipes]

        static func order(_ saved: [HomeSection], tabs: [TabItem]) -> [HomeSection] {
            var order = saved
            if !order.contains(where: \.isPage) { order = pages(tabs) + order }
            order = filling(order, from: usual)
            if let today = order.firstIndex(of: .today) {
                // Pages always led the old order, so a Today right under them was never moved.
                if order[..<today].allSatisfy(\.isPage) { order.insert(order.remove(at: today), at: 0) }
                let after = (order.firstIndex(of: .today) ?? 0) + 1
                order.insert(.week, at: after + order[after...].prefix(while: \.isPage).count)
            }
            return order
        }

        static func hidden(_ saved: [HomeSection], order: [HomeSection], tabs: [TabItem]) -> Set<HomeSection> {
            var hidden = Set(saved).union(usual.filter { section in
                guard !order.contains(section) else { return false }
                if let tab = section.tab { return !tabs.contains(tab) }
                return section == .discover
            })
            if hidden.contains(.today), hidden.contains(.planPage) { hidden.insert(.week) }
            // It started off, and any edit wrote that down, so it isn't a choice.
            return hidden.subtracting([.recipesPage])
        }

        /// In the old tab order.
        private static func pages(_ tabs: [TabItem]) -> [HomeSection] {
            let pages = usual.filter(\.isPage)
            func place(_ page: HomeSection) -> Int { page.tab.flatMap(tabs.firstIndex) ?? tabs.count }
            return pages.enumerated().sorted { (place($0.element), $0.offset) < (place($1.element), $1.offset) }.map(\.element)
        }
    }

    static func raw(_ sections: some Sequence<HomeSection>) -> String { sections.map(\.rawValue).joined(separator: ",") }

    /// The saved order and hidden lists after showing or hiding `section`.
    static func showing(_ section: HomeSection, _ shown: Bool, order: String, hidden: String) -> (order: String, hidden: String) {
        var sections = Self.hidden(hidden, order: order)
        if shown { sections.remove(section) } else { sections.insert(section) }
        return (raw(Self.order(order)), raw(allCases.filter(sections.contains)))
    }

    /// The saved lists after dragging `listed` rows; rows that aren't listed stay after the one they followed.
    static func moving(_ listed: [HomeSection], from: IndexSet, to: Int, order: String, hidden: String) -> (order: String, hidden: String) {
        var moved = listed
        moved.move(fromOffsets: from, toOffset: to)
        let sections = Self.hidden(hidden, order: order)
        return (raw(filling(moved, from: Self.order(order))), raw(allCases.filter(sections.contains)))
    }

    /// Runs of pages share a grid, and with room, two short lists next to each other share a row.
    static func blocks(_ sections: [HomeSection], pairs: Bool = false) -> [HomeBlock] {
        var blocks: [HomeBlock] = []
        for section in sections {
            if section.isPage, case .pages(let run) = blocks.last {
                blocks[blocks.count - 1] = .pages(run + [section])
            } else if pairs, section.canPair, case .section(let first) = blocks.last, first.canPair {
                blocks[blocks.count - 1] = .pair(first, section)
            } else {
                blocks.append(section.isPage ? .pages([section]) : .section(section))
            }
        }
        return blocks
    }
}

enum HomeBlock: Identifiable {
    case pages([HomeSection])
    case pair(HomeSection, HomeSection)
    case section(HomeSection)

    var isPages: Bool { if case .pages = self { true } else { false } }

    var hasHeading: Bool {
        switch self {
        case .pages, .section(.today): false
        default: true
        }
    }

    var id: String {
        switch self {
        case .pages(let pages): pages.map(\.rawValue).joined(separator: "+")
        case .pair(let first, let second): "\(first.rawValue)+\(second.rawValue)"
        case .section(let section): section.rawValue
        }
    }
}
