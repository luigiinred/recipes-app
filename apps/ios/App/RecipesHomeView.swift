#if os(iOS)
import RecipeKit
import SwiftUI

enum RecipeSort: String, CaseIterable {
    case recent, title, rating, quickest, lastCooked, shuffle

    var title: String {
        switch self {
        case .recent: "Most Recent"
        case .title: "Name"
        case .rating: "Rating"
        case .quickest: "Quickest"
        case .lastCooked: "Last Cooked"
        case .shuffle: "Shuffle"
        }
    }

    var symbol: String {
        switch self {
        case .recent: "clock"
        case .title: "textformat"
        case .rating: "star"
        case .quickest: "timer"
        case .lastCooked: "frying.pan"
        case .shuffle: "shuffle"
        }
    }

    /// `seed` keeps a shuffle in the same order until it is shuffled again.
    func sorted(_ recipes: [Recipe], seed: Int = 0) -> [Recipe] {
        switch self {
        case .recent:
            recipes.sorted { $0.createdAt > $1.createdAt }
        case .title:
            recipes.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        case .rating:
            recipes.sorted { ($0.rating ?? 0, $0.isFavorite ? 1 : 0, $0.createdAt) > ($1.rating ?? 0, $1.isFavorite ? 1 : 0, $1.createdAt) }
        case .quickest:
            recipes.sorted { ($0.totalMinutes ?? .max, $0.title) < ($1.totalMinutes ?? .max, $1.title) }
        case .lastCooked:
            recipes.sorted { ($0.lastMade ?? .distantPast, $0.createdAt) > ($1.lastMade ?? .distantPast, $1.createdAt) }
        case .shuffle:
            recipes.sorted { Self.rank($0.id, seed) < Self.rank($1.id, seed) }
        }
    }

    private static func rank(_ id: UUID, _ seed: Int) -> Int {
        var hasher = Hasher()
        hasher.combine(seed)
        hasher.combine(id)
        return hasher.finalize()
    }
}

/// A "Show only" filter in the Recipes home's filter sheet.
enum QuickFilter: String, CaseIterable {
    case under30, under60, liked, upNext, ideas, notMade, videos

    func title(_ style: RatingStyle) -> String {
        switch self {
        case .under30: "Under 30 min"
        case .under60: "Under 1 hour"
        case .liked: style == .stars ? "Top Rated" : "Favorites"
        case .upNext: "Up Next"
        case .ideas: "Ideas"
        case .notMade: "Not Made Yet"
        case .videos: "Videos"
        }
    }

    func symbol(_ style: RatingStyle) -> String {
        switch self {
        case .under30: "clock"
        case .under60: "hourglass"
        case .liked: style == .stars ? "star" : "heart"
        case .upNext: "text.line.first.and.arrowtriangle.forward"
        case .ideas: "lightbulb"
        case .notMade: "sparkles"
        case .videos: "play.rectangle"
        }
    }

    func matches(_ recipe: Recipe, _ style: RatingStyle) -> Bool {
        switch self {
        case .under30: (recipe.totalMinutes ?? .max) <= 30
        case .under60: (recipe.totalMinutes ?? .max) <= 60
        case .liked: style == .stars ? (recipe.rating ?? 0) >= 4 : recipe.isFavorite
        case .upNext: recipe.wantToCook
        case .ideas: recipe.isIdea
        case .notMade: recipe.timeline.isEmpty && !recipe.isIdea
        case .videos: recipe.youTubeVideoID != nil
        }
    }
}


/// A chip in the Search tab's quick filter row: a "Show only" filter or a tag. Settings picks them and their order.
enum QuickChip: Hashable {
    case filter(QuickFilter)
    case tag(String)

    static let defaults: [QuickChip] = [.liked, .upNext, .under30, .under60, .ideas, .notMade, .videos].map { .filter($0) }

    static func parse(_ raw: String) -> [QuickChip] {
        raw.split(separator: "\n").compactMap { QuickChip(token: String($0)) }
    }

    static func raw(_ chips: [QuickChip]) -> String { chips.map(\.token).joined(separator: "\n") }

    init?(token: String) {
        if token.hasPrefix("tag:") { self = .tag(String(token.dropFirst(4))) }
        else if let filter = QuickFilter(rawValue: token) { self = .filter(filter) }
        else { return nil }
    }

    var token: String {
        switch self {
        case .filter(let filter): filter.rawValue
        case .tag(let path): "tag:\(path)"
        }
    }

    func title(_ style: RatingStyle) -> String {
        switch self {
        case .filter(let filter): filter.title(style)
        case .tag(let path): CategoryTree.components(path).last ?? path
        }
    }

    func symbol(_ style: RatingStyle) -> String {
        switch self {
        case .filter(let filter): filter.symbol(style)
        case .tag: "tag"
        }
    }
}

/// A block on the Home page; Settings → Layout orders them and hides any. Page tiles next to each other share a grid.
enum HomeSection: String, CaseIterable, Identifiable {
    case discoverPage = "page.feeds", planPage = "page.plan", groceriesPage = "page.groceries",
         recipesPage = "page.recipes", drinksPage = "page.drinks"
    case today, upNext, favorites, tags, discover, feeds, drinks, recipes

    var isPage: Bool { rawValue.hasPrefix("page.") }

    /// The tab a page tile stood for before Home held them, so its old order and visibility carry over.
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

    var id: Self { self }

    var title: String {
        switch self {
        case .discoverPage: "Discover"
        case .planPage: "Plan"
        case .groceriesPage: "Groceries"
        case .recipesPage: "All Recipes"
        case .drinksPage: "Drinks"
        case .today: "Today"
        case .upNext: "Up Next"
        case .favorites: "Favorites"
        case .tags: "Tags"
        case .discover: "Discover"
        case .feeds: "Feeds"
        case .drinks: "Drinks"
        case .recipes: "Recipes"
        }
    }

    var symbol: String {
        switch self {
        case .discoverPage: "safari"
        case .planPage: "calendar"
        case .groceriesPage: "checklist"
        case .recipesPage: "book.closed"
        case .drinksPage: "wineglass"
        case .today: "sun.max"
        case .upNext: "text.line.first.and.arrowtriangle.forward"
        case .favorites: "heart"
        case .tags: "tag"
        case .discover: "binoculars"
        case .feeds: "dot.radiowaves.up.forward"
        case .drinks: "wineglass"
        case .recipes: "book.closed"
        }
    }

    var detail: String {
        switch self {
        case .discoverPage: "A tile that opens your feeds and search sources."
        case .planPage: "A tile that opens your week of meals."
        case .groceriesPage: "A tile that opens your shopping list."
        case .recipesPage: "A tile that opens every recipe."
        case .drinksPage: "A tile that opens cocktails by spirit or ingredient."
        case .today: "What's planned for today."
        case .upNext: "The recipes you've queued to cook."
        case .favorites: "The recipes you've hearted."
        case .tags: "Your top-level tags as photo tiles."
        case .discover: "Mealie servers shared with you."
        case .feeds: "The newest posts from recipe sites you follow."
        case .drinks: "Your favorite drinks."
        case .recipes: "Your first five recipes, with View All."
        }
    }

    var isOnByDefault: Bool { self != .discover && self != .recipesPage }

    private static func parse(_ raw: String) -> [HomeSection] {
        raw.split(separator: ",").compactMap { HomeSection(rawValue: String($0)) }
    }

    /// Page tiles in the old tab order, for a saved Home order from before it held them.
    private static func pages(tabs: [TabItem]) -> [HomeSection] {
        let pages = allCases.filter(\.isPage)
        return pages.sorted { a, b in
            let i = a.tab.flatMap(tabs.firstIndex) ?? Int.max, j = b.tab.flatMap(tabs.firstIndex) ?? Int.max
            return i != j ? i < j : pages.firstIndex(of: a)! < pages.firstIndex(of: b)!
        }
    }

    /// Every section in its saved order; ones the saved order doesn't list go after the section they follow by default.
    static func order(_ raw: String, tabs: [TabItem] = AppSettings.tabs(UserDefaults.standard.string(forKey: AppSettings.Key.tabOrder) ?? "")) -> [HomeSection] {
        var order = parse(raw)
        if !order.contains(where: \.isPage) { order = pages(tabs: tabs) + order }
        for section in allCases where !order.contains(section) {
            let previous = allCases.prefix { $0 != section }.last { order.contains($0) }
            order.insert(section, at: previous.flatMap { order.firstIndex(of: $0) }.map { $0 + 1 } ?? 0)
        }
        return order
    }

    /// Sections the saved order doesn't list yet keep their default visibility; a page tile keeps its old tab's.
    static func hidden(_ raw: String, order orderRaw: String, tabs: [TabItem] = AppSettings.tabs(UserDefaults.standard.string(forKey: AppSettings.Key.tabOrder) ?? "")) -> Set<HomeSection> {
        let known = parse(orderRaw)
        return Set(parse(raw)).union(allCases.filter { section in
            guard !known.contains(section) else { return false }
            if let tab = section.tab { return !tabs.contains(tab) }
            return !section.isOnByDefault
        })
    }

    static func raw(_ sections: some Sequence<HomeSection>) -> String { sections.map(\.rawValue).joined(separator: ",") }

    /// The saved order and hidden lists after showing or hiding `section`.
    static func showing(_ section: HomeSection, _ shown: Bool, order: String, hidden: String) -> (order: String, hidden: String) {
        var sections = Self.hidden(hidden, order: order)
        if shown { sections.remove(section) } else { sections.insert(section) }
        return (raw(Self.order(order)), raw(allCases.filter(sections.contains)))
    }

    /// Runs of page tiles become one grid; every other section stands alone.
    static func blocks(_ sections: [HomeSection]) -> [HomeBlock] {
        var blocks: [HomeBlock] = []
        for section in sections {
            if section.isPage, case .pages(let run) = blocks.last {
                blocks[blocks.count - 1] = .pages(run + [section])
            } else {
                blocks.append(section.isPage ? .pages([section]) : .section(section))
            }
        }
        return blocks
    }
}

enum HomeBlock: Identifiable {
    case pages([HomeSection])
    case section(HomeSection)

    var id: String {
        switch self {
        case .pages(let pages): pages.map(\.rawValue).joined(separator: "+")
        case .section(let section): section.rawValue
        }
    }
}

/// Everything narrowing the Recipes home: a category, quick filters and a total time range.
struct HomeFilter: Equatable {
    static let timeStep = 10
    static let timeLimit = 120

    var scope = RecipeCollection.all
    var quick: Set<QuickFilter> = []
    /// Tags turned on from quick filter chips; a recipe needs every one.
    var tags: Set<String> = []
    var query = ""
    /// `timeLimit` means no maximum.
    var maxMinutes = HomeFilter.timeLimit

    var limitsTime: Bool { maxMinutes < Self.timeLimit }
    /// Search text doesn't count: Reset and the Filters badge leave it alone.
    var isActive: Bool { self != HomeFilter(query: query) }

    func apply(_ recipes: [Recipe], style: RatingStyle) -> [Recipe] {
        scope.filter(recipes).filter { recipe in
            quick.allSatisfy { $0.matches(recipe, style) } && fitsTime(recipe) && recipe.matches(query)
                && tags.allSatisfy { tag in recipe.tags.contains { CategoryTree.tag($0, isIn: tag) } }
        }
    }

    func contains(_ chip: QuickChip) -> Bool {
        switch chip {
        case .filter(let filter): quick.contains(filter)
        case .tag(let path): tags.contains(path)
        }
    }

    mutating func toggle(_ chip: QuickChip) {
        switch chip {
        case .filter(let filter): if quick.contains(filter) { quick.remove(filter) } else { quick.insert(filter) }
        case .tag(let path): if tags.contains(path) { tags.remove(path) } else { tags.insert(path) }
        }
    }

    func fitsTime(_ recipe: Recipe) -> Bool {
        guard limitsTime else { return true }
        guard let minutes = recipe.totalMinutes else { return false }
        return minutes <= maxMinutes
    }

    var timeTitle: String { limitsTime ? "Up to \(Self.minutes(maxMinutes))" : "Any time" }

    static func minutes(_ value: Int) -> String {
        value >= 60 && value % 60 == 0 ? "\(value / 60) hr" : "\(value) min"
    }
}

/// What the Recipes home is narrowed and sorted by, shared by the Recipes and Search tabs.
@Observable
final class HomeBrowsing {
    var filter = HomeFilter()
    var chosenSort: RecipeSort?
    var shuffleSeed = Int.random(in: .min ... .max)
}

/// The top of the Recipes tab (and the Search tab, with its query): every recipe, narrowed and sorted from the navigation bar.
struct RecipesHomeView: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var discover: DiscoverController
    @EnvironmentObject private var cook: CookSession
    @EnvironmentObject private var mealie: MealieSyncController
    @State private var refreshNote: String?
    @AppStorage(AppSettings.Key.ratingStyle) private var ratingStyleRaw = RatingStyle.favorites.rawValue
    @AppStorage(AppSettings.Key.homeSort) private var savedSort = RecipeSort.recent
    @AppStorage(AppSettings.Key.defaultSort) private var defaultSort = RecipeSort.recent
    @AppStorage(AppSettings.Key.remembersSort) private var remembersSort = true
    @AppStorage(AppSettings.Key.quickChips) private var quickChipsRaw = QuickChip.raw(QuickChip.defaults)
    @AppStorage(AppSettings.Key.homeSections) private var homeSectionsRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenHomeSectionsRaw = ""
    @AppStorage(AppSettings.Key.homeTipDismissed) private var homeTipDismissed = false
    @AppStorage(AppSettings.Key.drinksEnabled) private var drinksEnabled = false
    @AppStorage(AppSettings.Key.dismissedHomeCards) private var dismissedCardsRaw = ""
    @AppStorage(AppSettings.Key.tabOrder) private var hiddenTabsRaw = ""
    @State private var online = OnlineRecipeSearch()
    @StateObject private var drinkLookup = DrinksController()
    @State private var drinkMatches: [CocktailSummary] = []
    @State private var keyboardShown = false
    @State private var freeTextItem: FreeTextItem?
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.referenceDate) private var referenceDate
    @Environment(HomeBrowsing.self) private var browsing
    @Environment(\.openRecipesRoute) private var openRoute
    @Environment(\.appAccent) private var accent
    @Binding var selection: Recipe.ID?
    var query = ""
    var showsQuickFilters = false
    /// The open search field floats at the bottom, so the filter chips sit above it.
    var searchFieldAtBottom = false
    /// The filter chips only show while typing, or once one is picked, so an open but idle search stays clean.
    var keyboardIsUp = false
    /// Shows one tag's page with its own filters instead of the shared home.
    var tag: String?
    /// Lists every recipe instead of the home's first few.
    var showsAllRecipes = false
    /// The first tab's own page, which carries the Settings gear on iPhone.
    var isTabRoot = false
    /// Home Screen mode: a link to every other page, in place of the tab bar.
    var showsPages = false
    /// The search lives in the bottom bar, so Add sits beside it at the bottom left.
    var addsBesideSearch = false
    var onScroll: (() -> Void)?

    private var filter: HomeFilter {
        get {
            var filter = tag == nil ? browsing.filter : tagFilter
            filter.query = query
            if let tag { filter.scope = .category(tag) }
            return filter
        }
        nonmutating set {
            var filter = newValue
            filter.query = ""
            if tag == nil { browsing.filter = filter } else { tagFilter = filter }
        }
    }
    @State private var tagFilter = HomeFilter()
    private var chosenSort: RecipeSort? {
        get { browsing.chosenSort }
        nonmutating set { browsing.chosenSort = newValue }
    }
    private var shuffleSeed: Int {
        get { browsing.shuffleSeed }
        nonmutating set { browsing.shuffleSeed = newValue }
    }
    @State private var choosingFilter = false
    @State private var pinnedWidth: CGFloat = 0
    /// A line of chip text, so icon-only chips are as tall as the labeled ones.
    @ScaledMetric(relativeTo: .body) private var chipLine: CGFloat = 22
    @State private var titleInBar = false
    @State private var tagShelfWidth: CGFloat = 0
    @State private var tagsExpanded = false
    @State private var tagPage: Int?
    @State private var editing: Recipe?
    @State private var showingSettings = false

    private var ratingStyle: RatingStyle { RatingStyle(rawValue: ratingStyleRaw) ?? .favorites }
    private var isRegular: Bool { sizeClass == .regular }
    private var margin: CGFloat { isRegular ? 28 : 20 }
    private var sort: RecipeSort { remembersSort ? savedSort : chosenSort ?? defaultSort }
    private var sortBinding: Binding<RecipeSort> {
        Binding(get: { sort }, set: choose)
    }

    private var items: [Recipe] { sort.sorted(filter.apply(library.recipes, style: ratingStyle), seed: shuffleSeed) }

    static let homeRecipeLimit = 5
    static let sectionGap: CGFloat = 36

    /// The home shows its first few recipes under a Recipes heading; searching, tag pages and View All show them all.
    private var isHome: Bool { tag == nil && !showsAllRecipes && !showsQuickFilters && query.isEmpty }

    private var sections: [HomeSection] {
        guard isHome else { return [.tags, .recipes] }
        let hidden = HomeSection.hidden(hiddenHomeSectionsRaw, order: homeSectionsRaw)
        return HomeSection.order(homeSectionsRaw).filter { section in
            !hidden.contains(section) && (showsPages || !section.isPage) && (drinksEnabled || !section.needsDrinks)
        }
    }

    private var todayPicks: [HeroPick] {
        let key = DayKey.string(from: referenceDate ?? Date())
        return library.mealPlan.filter { $0.day == key }.sorted { ($0.meal.order, $0.title) < ($1.meal.order, $1.title) }
            .map { entry in
                // A meal synced from Mealie or typed in may have no recipe here; show it by title.
                let recipe = entry.recipeID.flatMap(library.recipe(id:)) ?? Recipe(id: entry.recipeID ?? entry.id, title: entry.title)
                return HeroPick(recipe: recipe, kicker: entry.meal.title)
            }
    }

    private var favoritePicks: [HeroPick] {
        RecipeCollection.favorites.filter(library.recipes).prefix(5).map { HeroPick(recipe: $0, kicker: "Favorite") }
    }

    private var upNextPicks: [HeroPick] {
        library.upNext.prefix(5).map { item in
            switch item {
            case .recipe(let recipe): HeroPick(recipe: recipe, kicker: "Up Next")
            case .note(let note): HeroPick(recipe: Recipe(id: note.id, title: note.title), kicker: "Up Next")
            }
        }
    }


    /// A pick with no recipe behind it is a note in Up Next or a meal typed into the plan.
    private func openPick(_ id: UUID) {
        if library.recipe(id: id) != nil { selection = id }
        else if let note = library.upNextNotes.first(where: { $0.id == id }) { freeTextItem = .note(note) }
        else if let entry = library.mealPlan.first(where: { $0.id == id && $0.recipeID == nil }) { freeTextItem = .entry(entry) }
        else { router.destination = .plan }
    }

    private func picks(for section: HomeSection) -> [HeroPick] {
        switch section {
        case .today: todayPicks
        case .upNext: upNextPicks
        case .favorites: favoritePicks
        case .tags, .discover, .feeds, .drinks, .recipes, .discoverPage, .planPage, .groceriesPage, .recipesPage, .drinksPage: []
        }
    }

    private var title: String {
        guard filter.scope == .all else { return filter.scope.title }
        if isHome { return "Kitchen" }
        return showsAllRecipes ? "Recipes" : "My Recipes"
    }

    var body: some View {
        Group {
            if library.recipes.isEmpty, !(isHome && library.isLoaded) {
                EmptyLibraryView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isRegular {
                grid
            } else {
                list
            }
        }
        .themedCanvas()
        .navigationTitle(titleInBar && !isHome ? title : "")
        .navigationSubtitle(titleInBar && !isHome ? Self.countText(items.count) : "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .recipeActions(selection: $selection, addsAtTrailing: isHome, addsBesideSearch: addsBesideSearch)
        .task(id: onlineQuery) { await searchOnline() }
        .task(id: drinksEnabled ? onlineQuery : "") { await searchDrinks() }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardShown = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardShown = false }
        .toolbar {
            if !library.recipes.isEmpty, !isHome {
                ToolbarItem(placement: .primaryAction) { sortMenu }
            }
        }
        .safeAreaBar(edge: .bottom) {
            if showsQuickFilters, !library.recipes.isEmpty, keyboardIsUp || filter.isActive { quickFilterBar }
        }
        .sheet(isPresented: $choosingFilter) {
            HomeFilterSheet(filter: Binding(get: { filter }, set: { filter = $0 }), ratingStyle: ratingStyle)
        }
        .sheet(isPresented: $showingSettings) { SettingsView() }
        .sheet(item: $freeTextItem) { FreeTextSheet(item: $0) { selection = $0 } }
        .sheet(item: $editing) { recipe in
            RecipeEditorView(recipe: recipe) { saved, image, steps in Task { await library.save(saved, image: image, steps: steps) } }
        }
    }

    private var list: some View {
        let all = items
        let items = isHome ? Array(all.prefix(Self.homeRecipeLimit)) : all
        return List(selection: $selection) {
            Section {
                // While searching the shelves carry their own titles, My Recipes among them.
                if query.isEmpty {
                    header(count: all.count)
                        .listRowInsets(EdgeInsets(top: 8, leading: margin, bottom: 12, trailing: margin))
                        .listRowSeparator(.hidden)
                        .themedRow()
                }
                if isHome, !homeTipDismissed {
                    customizeTip
                        .listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: Self.sectionGap, trailing: margin))
                        .listRowSeparator(.hidden)
                        .themedRow()
                }
                ForEach(HomeSection.blocks(sections)) { block in
                    switch block {
                    case .pages(let pages):
                        #if os(iOS)
                        HomePages(pages: pages)
                            .listRowInsets(EdgeInsets(top: 0, leading: margin, bottom: Self.sectionGap, trailing: margin))
                            .listRowSeparator(.hidden)
                            .themedRow()
                        #endif
                    case .section(let section):
                        listSection(section, items: items, total: all.count)
                    }
                }
            }
            .listSectionSeparator(.hidden)
        }
        // List keeps rows in their old places when whole sections reorder, so rebuild it.
        .id(sections)
        .listStyle(.plain)
        .scrollDismissesKeyboard(.immediately)
        .onScrollPhaseChange { _, phase in if phase == .interacting { onScroll?() } }
        .refreshable { await refresh() }
        .refreshNote(refreshNote)
        .animation(.snappy, value: items.map(\.id))
    }

    @ViewBuilder
    private func listSection(_ section: HomeSection, items: [Recipe], total: Int) -> some View {
        switch section {
        case .today, .upNext, .favorites:
            let picks = picks(for: section)
            if !picks.isEmpty {
                heroSection(section, picks: picks)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: Self.sectionGap, trailing: 0))
                    .listRowSeparator(.hidden)
                    .themedRow()
            } else if let empty = emptyCard(section) {
                empty
                    .listRowInsets(EdgeInsets(top: 4, leading: margin, bottom: Self.sectionGap, trailing: margin))
                    .listRowSeparator(.hidden)
                    .themedRow()
            }
        case .tags:
            if showsTags {
                tagsRow
                    .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: Self.sectionGap, trailing: 0))
                    .listRowSeparator(.hidden)
                    .themedRow()
            }
        case .discover:
            if !discover.sources.isEmpty {
                discoverSection
                    .listRowInsets(EdgeInsets(top: 4, leading: margin, bottom: Self.sectionGap, trailing: margin))
                    .listRowSeparator(.hidden)
                    .themedRow()
            }
        case .feeds:
            if showsFeedShelf {
                feedsRow
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: Self.sectionGap, trailing: 0))
                    .listRowSeparator(.hidden)
                    .themedRow()
            } else if let empty = emptyCard(section) {
                empty
                    .listRowInsets(EdgeInsets(top: 4, leading: margin, bottom: Self.sectionGap, trailing: margin))
                    .listRowSeparator(.hidden)
                    .themedRow()
            }
        case .drinks:
            if showsDrinks {
                drinksRow
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: Self.sectionGap, trailing: 0))
                    .listRowSeparator(.hidden)
                    .themedRow()
            }
        case .recipes:
            if let empty = emptyCard(section) {
                empty
                    .listRowInsets(EdgeInsets(top: 4, leading: margin, bottom: Self.sectionGap, trailing: margin))
                    .listRowSeparator(.hidden)
                    .themedRow()
            } else {
            if isHome {
                recipesHeader(count: total)
                    .listRowInsets(EdgeInsets(top: 4, leading: margin, bottom: 8, trailing: margin))
                    .listRowSeparator(.hidden)
                    .themedRow()
            }
                if !query.isEmpty, !items.isEmpty {
                    // Searching, results come in App Store–style shelves: yours first, then each place online.
                    RowShelf(title: "My Recipes", margin: margin, items: items) { recipe in
                        Button { selection = recipe.id } label: { RecipeRow(recipe: recipe) }
                            .buttonStyle(.plain)
                            .draggable(RecipeDragItem(id: recipe.id))
                            .contextMenu { recipeMenu(recipe) }
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 16, trailing: 0))
                    .listRowSeparator(.hidden)
                    .themedRow()
                } else {
                    ForEach(items) { recipe in
                        RecipeCard(recipe: recipe)
                        .tag(recipe.id)
                        .themedRow()
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 12, leading: margin, bottom: 20, trailing: margin))
                        .recipeSwipeActions(for: recipe)
                        .draggable(RecipeDragItem(id: recipe.id))
                        .contextMenu { recipeMenu(recipe) }
                    }
                }
                if !drinkMatches.isEmpty {
                    DrinkSearchShelf(query: onlineQuery, drinks: drinkMatches, controller: drinkLookup, margin: margin)
                        .listRowInsets(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 0))
                        .listRowSeparator(.hidden)
                        .themedRow()
                }
                if items.isEmpty, showsNoMatches { noMatches.listRowSeparator(.hidden).themedRow() }
                if !query.isEmpty, !discover.sources.isEmpty {
                    DiscoverSearchMatches(query: query)
                        .listRowInsets(EdgeInsets(top: 12, leading: margin, bottom: 12, trailing: margin))
                        .listRowSeparator(.hidden)
                        .themedRow()
                }
                if !onlineQuery.isEmpty { onlineRows }
            }
        case .discoverPage, .planPage, .groceriesPage, .recipesPage, .drinksPage:
            EmptyView()
        }
    }

    private var grid: some View {
        let all = items
        let items = isHome ? Array(all.prefix(Self.homeRecipeLimit)) : all
        return ScrollView {
            VStack(alignment: .leading, spacing: Self.sectionGap) {
                header(count: all.count).padding(.horizontal, margin)
                if isHome, !homeTipDismissed { customizeTip.padding(.horizontal, margin) }
                ForEach(sections.filter { !$0.isPage }) { section in
                    gridSection(section, items: items, total: all.count)
                }
            }
            .padding(.vertical, 16)
        }
        .scrollDismissesKeyboard(.immediately)
        .onScrollPhaseChange { _, phase in if phase == .interacting { onScroll?() } }
        .refreshable { await refresh() }
        .refreshNote(refreshNote)
        .animation(.snappy, value: items.map(\.id))
        .reviewPromptInset()
    }

    @ViewBuilder
    private func gridSection(_ section: HomeSection, items: [Recipe], total: Int) -> some View {
        switch section {
        case .today, .upNext, .favorites:
            let picks = picks(for: section)
            if !picks.isEmpty { heroSection(section, picks: picks) }
            else if let empty = emptyCard(section) { empty.padding(.horizontal, margin) }
        case .tags:
            if showsTags { tagsRow }
        case .discover:
            if !discover.sources.isEmpty { discoverSection.padding(.horizontal, margin) }
        case .feeds:
            if showsFeedShelf { feedsRow } else if let empty = emptyCard(section) { empty.padding(.horizontal, margin) }
        case .drinks:
            if showsDrinks { drinksRow }
        case .recipes:
            if let empty = emptyCard(section) { empty.padding(.horizontal, margin) } else {
            if isHome { recipesHeader(count: total).padding(.horizontal, margin) }
            GridSection(title: nil, minimum: 260, spacing: 24) {
                ForEach(items) { recipe in
                    Button { selection = recipe.id } label: { RecipeCard(recipe: recipe) }
                        .buttonStyle(.plain)
                        .draggable(RecipeDragItem(id: recipe.id))
                        .contextMenu { recipeMenu(recipe) }
                }
            }
            .padding(.horizontal, margin)
            if !drinkMatches.isEmpty { DrinkSearchShelf(query: onlineQuery, drinks: drinkMatches, controller: drinkLookup, margin: margin) }
            if items.isEmpty, showsNoMatches { noMatches }
            if !query.isEmpty, !discover.sources.isEmpty { DiscoverSearchMatches(query: query).padding(.horizontal, margin) }
            if !onlineQuery.isEmpty { onlineGrid }
            }
        case .discoverPage, .planPage, .groceriesPage, .recipesPage, .drinksPage:
            EmptyView()
        }
    }

    private var customizeTip: some View {
        InlineAlert(symbol: "house", title: "Make the Kitchen yours", message: "Reorder sections or turn off the ones you don't use.",
                    linkTitle: "Customize the Kitchen", action: {
                        homeTipDismissed = true
                        openRoute(.homeSettings)
                    }, onDismiss: { homeTipDismissed = true })
    }

    private func heroSection(_ section: HomeSection, picks: [HeroPick]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HomeSectionHeader(title: section.title, accessory: heroAccessory(section))
                .padding(.horizontal, margin)
            HeroCarousel(picks: picks, margin: margin) { openPick($0) } actions: { recipe in
                if library.recipe(id: recipe.id) != nil {
                    if section == .upNext {
                        Button("Made It", systemImage: "checkmark.circle") { Task { await library.logMade(recipe) } }
                        Button("Cook", systemImage: "frying.pan") { cook.start(recipe) }
                            .disabled(recipe.steps.isEmpty)
                        Divider()
                    }
                    recipeMenu(recipe)
                }
            }
        }
    }


    private func shows(_ tab: MainTab) -> Bool { !AppSettings.hiddenTabs(hiddenTabsRaw).contains(tab) }

    /// What a Home section says when it has nothing to show yet, and where its tap leads.
    private func emptyCard(_ section: HomeSection) -> AnyView? {
        guard isHome, !dismissedCardsRaw.split(separator: ",").contains(Substring(section.rawValue)) else { return nil }
        switch section {
        case .today where shows(.plan):
            return AnyView(emptyCard(section, symbol: "calendar.badge.plus", heading: "Nothing planned for today",
                                     message: "Plan a meal, or create a plan for the whole week.") { router.destination = .plan })
        case .upNext where shows(.plan):
            return AnyView(emptyCard(section, symbol: "text.line.first.and.arrowtriangle.forward", heading: "Line up what to cook",
                                     message: "Swipe a recipe left, or use its ⋯ menu, to add it to Up Next. Planning it takes it off.") { openRoute(.plan) })
        case .favorites where !library.recipes.isEmpty:
            return AnyView(emptyCard(section, symbol: "heart", heading: "Keep your favorites close",
                                     message: "Long-press a recipe, or use its ⋯ menu, and choose Favorite.", action: nil))
        case .feeds where library.feeds.isEmpty:
            return AnyView(emptyCard(section, symbol: "dot.radiowaves.up.forward", heading: "Follow recipe sites",
                                     message: "Discover blogs, magazines and YouTube channels and see their newest recipes here.") { openRoute(.feeds) })
        case .recipes where library.recipes.isEmpty:
            return AnyView(emptyCard(section, symbol: "plus.circle", heading: "Add your first recipe",
                                     message: "Tap + to paste a link or scan a page, or share one from Safari or YouTube.", action: nil))
        default:
            return nil
        }
    }

    private func emptyCard(_ section: HomeSection, symbol: String, heading: String, message: String, action: (() -> Void)?) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle(section.title)
            InlineAlert(symbol: symbol, title: heading, message: message, action: action) {
                dismissedCardsRaw = (dismissedCardsRaw.split(separator: ",").map(String.init) + [section.rawValue]).joined(separator: ",")
            }
        }
    }

    private var discoverSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionTitle(HomeSection.discover.title)
            DiscoverEntryTile(sources: discover.sources)
        }
    }

    private var tagNodes: [CategoryNode] {
        guard let tag else { return library.categoryTree }
        return CategoryTree.node(at: tag, in: library.categoryTree)?.children ?? []
    }

    /// Searching hides the tags unless one is already narrowing the results.
    private var showsTags: Bool {
        !tagNodes.isEmpty && (!showsQuickFilters || filter.scope != .all)
    }

    private var tagColumns: Int {
        max(1, Int((tagShelfWidth - 2 * margin + TagTile.spacing) / (TagTile.minWidth + TagTile.spacing)))
    }

    /// Tiles grow to fill the row, so each page spans the full width.
    private var tagWidth: CGFloat {
        let columns = CGFloat(tagColumns)
        return max(TagTile.minWidth, (tagShelfWidth - 2 * margin - (columns - 1) * TagTile.spacing) / columns)
    }

    private var tagRows: [[CategoryNode]] {
        let tree = tagNodes, columns = tagColumns
        return stride(from: 0, to: tree.count, by: columns).map { Array(tree[$0..<min($0 + columns, tree.count)]) }
    }

    /// Two rows a page once the tags overflow one row.
    private var tagPages: [[[CategoryNode]]] {
        let rows = tagRows
        return stride(from: 0, to: rows.count, by: 2).map { Array(rows[$0..<min($0 + 2, rows.count)]) }
    }

    private var tagsRow: some View {
        let pages = tagPages
        return VStack(alignment: .leading, spacing: 20) {
            HomeSectionHeader(title: "Tags", accessory: pages.count > 1
                ? .init(title: tagsExpanded ? "Show Less" : "Show All", symbol: "chevron.down", turned: tagsExpanded,
                        accessibilityLabel: tagsExpanded ? "Show Fewer Tags" : "Show All Tags") { toggleTags() }
                : nil)
            .padding(.horizontal, margin)
            if tagsExpanded {
                tagGrid(tagRows)
                    .padding(.horizontal, margin)
                    .transition(.opacity)
            } else {
                VStack(spacing: 14) {
                    tagPager(pages)
                    if pages.count > 1 { TagPageDots(count: pages.count, current: tagPage ?? 0) }
                }
                .transition(.opacity)
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { tagShelfWidth = $0 }
        .clipped()
    }

    private func tagPager(_ pages: [[[CategoryNode]]]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: TagTile.spacing) {
                ForEach(pages.indices, id: \.self) { index in
                    tagGrid(pages[index])
                        .frame(width: max(tagShelfWidth - 2 * margin, 0), alignment: .topLeading)
                        .id(index)
                }
            }
            .scrollTargetLayout()
        }
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
        .scrollPosition(id: $tagPage)
        .scrollDisabled(pages.count < 2)
        .scrollClipDisabled()
    }

    private func tagGrid(_ rows: [[CategoryNode]]) -> some View {
        VStack(alignment: .leading, spacing: 20) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(alignment: .top, spacing: TagTile.spacing) {
                    ForEach(row) { tagTile($0) }
                }
            }
        }
    }

    /// Expanding starts from the first page, so its rows stay put while the rest open beneath them.
    private func toggleTags() {
        if tagsExpanded {
            withAnimation(.smooth(duration: 0.4)) { tagsExpanded = false }
            tagPage = 0
        } else {
            tagPage = 0
            withAnimation(.smooth(duration: 0.4)) { tagsExpanded = true }
        }
    }

    private var showsFeedShelf: Bool { isHome && !library.feeds.isEmpty }

    private var showsDrinks: Bool { isHome && drinksEnabled && !library.favoriteDrinks.isEmpty }

    private var drinksRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: HomeSection.drinks.title,
                              accessory: .init(title: "View All", accessibilityLabel: "View All Drinks") { openRoute(.drinks) })
                .padding(.horizontal, margin)
            HomeDrinksShelf(margin: margin, cardWidth: isRegular ? 300 : 260)
        }
    }

    private var feedsRow: some View {
        VStack(alignment: .leading, spacing: 12) {
            HomeSectionHeader(title: HomeSection.feeds.title,
                              accessory: .init(title: "View All", accessibilityLabel: "View All Feeds") { openRoute(.feeds) })
                .padding(.horizontal, margin)
            FeedShelf(margin: margin, cardWidth: isRegular ? 300 : 260)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        HomeSectionHeader(title: text)
    }

    private func heroAccessory(_ section: HomeSection) -> HomeSectionHeader.Accessory? {
        switch section {
        case .today: .init(title: "View Plan") { router.destination = .plan }
        case .upNext: .init(title: "View All", accessibilityLabel: "View All of Up Next") { openRoute(.plan) }
        case .favorites: .init(title: "View All", accessibilityLabel: "View All Favorites") { openRoute(.collection(.favorites)) }
        default: nil
        }
    }

    private func recipesHeader(count: Int) -> some View {
        HomeSectionHeader(title: "Recipes", accessory: count > Self.homeRecipeLimit
            ? .init(title: "View All", accessibilityLabel: "View All Recipes") { openRoute(.allRecipes) }
            : nil)
    }

    private func countLabel(_ count: Int) -> some View {
        Text(Self.countText(count))
            .appFont(.subheadline)
            .foregroundStyle(.secondary)
            .monospacedDigit()
            .contentTransition(.numericText())
    }

    private func tagTile(_ node: CategoryNode) -> some View {
        let collection = RecipeCollection.category(node.path)
        return TagTile(title: node.name, collection: collection, symbol: node.children.isEmpty ? "tag" : "folder",
                       count: count(in: collection), isOn: isWithin(node), width: tagWidth, route: .tag(node.path))
    }

    private func isWithin(_ node: CategoryNode) -> Bool {
        guard case .category(let path) = filter.scope else { return false }
        return CategoryTree.tag(path, isIn: node.path)
    }

    private func count(in collection: RecipeCollection) -> Int {
        var narrowed = filter
        narrowed.scope = collection
        return narrowed.apply(library.recipes, style: ratingStyle).count
    }

    /// Chosen filters shrink to icons pinned at the leading edge; the rest scroll under them and fade out.
    private var quickFilterBar: some View {
        let shown = QuickChip.parse(quickChipsRaw)
        let extra = filter.quick.map(QuickChip.filter).sorted { $0.token < $1.token } + filter.tags.sorted().map(QuickChip.tag)
        let chosen = (shown + extra.filter { !shown.contains($0) }).filter { filter.contains($0) }
        let others = shown.filter { !filter.contains($0) }
        let inset = margin + pinnedWidth + 8
        return ZStack(alignment: .leading) {
            ScrollView(.horizontal, showsIndicators: false) {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(others, id: \.self) { quick in
                            Button { filter.toggle(quick) } label: {
                                Label(quick.title(ratingStyle), systemImage: quick.symbol(ratingStyle))
                            }
                            .glassButton(isOn: false)
                        }
                    }
                }
            }
            .contentMargins(.leading, inset, for: .scrollContent)
            .contentMargins(.trailing, margin, for: .scrollContent)
            .scrollClipDisabled()
            .mask {
                HStack(spacing: 0) {
                    Color.clear.frame(width: max(inset - 20, 0))
                    LinearGradient(colors: [.clear, .black], startPoint: .leading, endPoint: .trailing).frame(width: 20)
                    Color.black
                }
                .padding(.vertical, -20)
            }
            Group {
                GlassEffectContainer(spacing: 8) {
                    HStack(spacing: 8) {
                        Button { choosingFilter = true } label: {
                            Label("Filters", systemImage: "line.3.horizontal.decrease")
                                .labelStyle(.iconOnly)
                                .frame(width: chipLine, height: chipLine)
                        }
                        .glassButton(isOn: filter.limitsTime || filter.scope != .all)
                        .buttonBorderShape(.circle)
                        .tint(filter.limitsTime || filter.scope != .all ? accent : nil)
                        ForEach(chosen, id: \.self) { quick in
                            Button { filter.toggle(quick) } label: {
                                Label(quick.title(ratingStyle), systemImage: quick.symbol(ratingStyle))
                                    .labelStyle(.iconOnly)
                                    .frame(width: chipLine, height: chipLine)
                            }
                            .glassButton(isOn: true)
                            .buttonBorderShape(.circle)
                            .tint(accent)
                            .accessibilityAddTraits(.isSelected)
                        }
                    }
                }
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { pinnedWidth = $0 }
                .padding(.leading, margin)
                .transition(.scale.combined(with: .opacity))
            }
        }
        .padding(.top, 6)
        // A bottom search field lifted by the on-screen keyboard is already in the safe area; without that keyboard it floats over it.
        .padding(.bottom, searchFieldAtBottom && !keyboardShown ? 70 : 6)
        .animation(.snappy, value: filter)
        .animation(.snappy, value: searchFieldAtBottom)
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort By", selection: sortBinding) {
                ForEach(RecipeSort.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            if sort == .shuffle {
                Button("Shuffle Again", systemImage: "arrow.trianglehead.2.clockwise") { choose(.shuffle) }
            }
        } label: {
            Label("Sort", systemImage: sort.symbol)
                .labelStyle(.iconOnly)
                .contentTransition(.symbolEffect(.replace))
        }
        .accessibilityValue(sort.title)
    }

    #if os(iOS)
    private var showsSettingsButton: Bool {
        isTabRoot && query.isEmpty && !isRegular && (showsPages || !AppSettings.tabs(hiddenTabsRaw).contains(.settings))
    }
    #endif

    static func countText(_ count: Int) -> String { count == 1 ? "1 recipe" : "\(count) recipes" }

    /// The page title sits here; once it scrolls under the bar, the bar shows it instead.
    private func header(count: Int) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .appFont(.largeTitle, weight: .bold)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                if !isHome { countLabel(count) }
            }
            Spacer(minLength: 0)
            #if os(iOS)
            if showsSettingsButton {
                Button { showingSettings = true } label: {
                    Image(systemName: "gearshape").font(.title3).frame(width: 36, height: 36)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .accessibilityLabel("Settings")
            }
            #endif
        }
        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).midY < 0 } action: { hidden in
            withAnimation(.easeInOut(duration: 0.2)) { titleInBar = hidden }
        }
    }

    /// What's searched online: the typed words, on the library's own search, while online search is on.
    private var onlineQuery: String {
        guard tag == nil else { return "" }
        return query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Online results stand in for "No Results" until they're in and there are none.
    private var showsNoMatches: Bool {
        onlineQuery.isEmpty || filter.isActive || (!online.isSearching && online.isEmpty)
    }

    /// Nothing in the library or online, so the empty state carries Search the Web.
    private var nothingFound: Bool {
        !onlineQuery.isEmpty && !filter.isActive && items.isEmpty && !online.isSearching && online.isEmpty && drinkMatches.isEmpty
    }

    private func searchDrinks() async {
        let text = drinksEnabled ? onlineQuery : ""
        guard !text.isEmpty else { drinkMatches = []; return }
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        let found = await drinkLookup.matching(text)
        if !Task.isCancelled { withAnimation(.snappy) { drinkMatches = found } }
    }

    private func searchOnline() async {
        let text = onlineQuery
        guard !text.isEmpty else { online.clear(); return }
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled else { return }
        await online.run(text, feeds: library.feeds)
    }

    @ViewBuilder
    private var onlineRows: some View {
        ForEach(OnlineRecipeSearch.Group.allCases) { group in
            let results = online.results(in: group)
            if !results.isEmpty {
                RowShelf(title: group.rawValue, margin: margin, items: results) { OnlineResultLink(result: $0, inShelf: true) }
                    .listRowInsets(EdgeInsets(top: 16, leading: 0, bottom: 16, trailing: 0))
                    .listRowSeparator(.hidden)
                    .themedRow()
            }
        }
        if online.isSearching {
            OnlineSearchProgress()
                .listRowInsets(EdgeInsets(top: 16, leading: margin, bottom: 8, trailing: margin))
                .listRowSeparator(.hidden)
                .themedRow()
        }
        if !nothingFound {
            SearchTheWebLink(query: onlineQuery)
                .listRowInsets(EdgeInsets(top: 16, leading: margin, bottom: 24, trailing: margin))
                .listRowSeparator(.hidden)
                .themedRow()
        }
    }

    @ViewBuilder
    private var onlineGrid: some View {
        ForEach(OnlineRecipeSearch.Group.allCases) { group in
            let results = online.results(in: group)
            if !results.isEmpty {
                RowShelf(title: group.rawValue, margin: margin, items: results) { OnlineResultLink(result: $0, inShelf: true) }
            }
        }
        if online.isSearching { OnlineSearchProgress().padding(.horizontal, margin) }
        if !nothingFound { SearchTheWebLink(query: onlineQuery, inList: false).padding(.horizontal, margin) }
    }

    @ViewBuilder
    private var noMatches: some View {
        if nothingFound {
            ContentUnavailableView {
                Label("No Results for “\(onlineQuery)”", systemImage: "magnifyingglass")
            } description: {
                Text("Nothing in your recipes or online matches.")
            } actions: {
                SearchTheWebLink(query: onlineQuery, inList: !isRegular)
            }
            .frame(maxWidth: .infinity)
        } else if !filter.isActive, !query.isEmpty {
            ContentUnavailableView.search(text: query).frame(maxWidth: .infinity)
        } else {
            filteredOut
        }
    }

    private var filteredOut: some View {
        ContentUnavailableView {
            Label("No Matches", systemImage: "line.3.horizontal.decrease.circle")
        } description: {
            Text("No recipes match these filters.")
        } actions: {
            Button("Clear Filters") { filter = HomeFilter() }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func recipeMenu(_ recipe: Recipe) -> some View {
        RecipeQuickActions(recipe: recipe)
        Button("Edit", systemImage: "pencil") { editing = recipe }
    }

    private func refresh() async {
        if mealie.isConnected {
            refreshNote = "Syncing \(library.recipes.count.formatted()) recipes with Mealie…"
            await mealie.syncNow()
        }
        refreshNote = "Checking \(library.recipes.count.formatted()) recipes…"
        await library.reload()
        refreshNote = Self.refreshSummary(count: library.recipes.count, report: mealie.isConnected ? mealie.lastReport : nil)
        Task {
            try? await Task.sleep(for: .seconds(3))
            withAnimation { refreshNote = nil }
        }
        if sort == .shuffle { withAnimation(.snappy) { shuffleSeed = .random(in: .min ... .max) } }
    }

    private static func refreshSummary(count: Int, report: MealieSync.Report?) -> String {
        let total = "\(count.formatted()) \(count == 1 ? "recipe" : "recipes")"
        guard let report else { return total }
        let changed = report.recipes.received + report.recipes.sent
        return changed > 0 ? "\(total) · \(changed) updated with Mealie" : "\(total) · up to date with Mealie"
    }

    private func choose(_ newSort: RecipeSort) {
        if newSort == .shuffle { shuffleSeed = .random(in: .min ... .max) }
        if remembersSort { savedSort = newSort } else { chosenSort = newSort }
    }

}

private extension View {
    /// A line of progress that sits under the pull-to-refresh spinner.
    func refreshNote(_ text: String?) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            if let text {
                Text(text)
                    .appFont(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .animation(.snappy, value: text)
    }

    @ViewBuilder
    func glassButton(isOn: Bool) -> some View {
        if isOn { buttonStyle(.glassProminent) } else { buttonStyle(.glass).foregroundStyle(.primary) }
    }
}

struct HeroPick: Identifiable {
    let recipe: Recipe
    let kicker: String

    var id: String { "\(kicker)-\(recipe.id)" }
}

/// The Today section: photo cards with half of the next one showing, so it's clear there are more to swipe to.
private struct HeroCarousel<Actions: View>: View {
    static var minCardWidth: CGFloat { 220 }

    let picks: [HeroPick]
    let margin: CGFloat
    let open: (Recipe.ID) -> Void
    @ViewBuilder let actions: (Recipe) -> Actions
    @State private var page: Int?
    @State private var width: CGFloat = 0

    private var available: CGFloat { max(width - 2 * margin, 0) }

    private var columns: Int {
        max(1, Int((available + TagTile.spacing) / (Self.minCardWidth + TagTile.spacing)))
    }

    /// Fills the row when every pick fits; otherwise leaves room for half a card more.
    private var cardWidth: CGFloat {
        let columns = CGFloat(columns)
        if picks.count <= Int(columns) { return max((available - (columns - 1) * TagTile.spacing) / columns, 0) }
        return max((available - columns * TagTile.spacing) / (columns + 0.5), 0)
    }

    var body: some View {
        VStack(spacing: 14) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: TagTile.spacing) {
                    ForEach(picks.indices, id: \.self) { index in
                        Button { open(picks[index].recipe.id) } label: { HeroCard(pick: picks[index]) }
                            .buttonStyle(.plain)
                            .contextMenu { actions(picks[index].recipe) }
                            .frame(width: cardWidth)
                            .id(index)
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollPosition(id: $page)
            .scrollDisabled(picks.count <= columns)
            .scrollClipDisabled()
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        }
    }
}

struct HeroCard: View {
    let pick: HeroPick

    var body: some View {
        PhotoCard(title: pick.recipe.title) {
            RecipeImageView(recipe: pick.recipe)
        } detail: {
            if let minutes = pick.recipe.totalMinutes {
                Label(HomeFilter.minutes(minutes), systemImage: "clock").appFont(.subheadline, weight: .medium)
            }
        }
        .recipeZoomSource(pick.recipe.id, in: "hero", cornerRadius: PhotoCard<EmptyView, EmptyView>.cornerRadius)
        .accessibilityAddTraits(.isButton)
    }
}

private struct TagPageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Circle()
                    .fill(index == current ? AnyShapeStyle(.primary) : AnyShapeStyle(.quaternary))
                    .frame(width: 7, height: 7)
            }
        }
        .frame(maxWidth: .infinity)
        .animation(.snappy, value: current)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}

/// A tag as a photo tile, from the newest recipe in it that has one, badged with how many recipes choosing it shows.
struct TagTile: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.appAccent) private var accent
    @Environment(\.openRecipesRoute) private var openRoute
    let title: String
    let collection: RecipeCollection
    let symbol: String
    let count: Int
    var isOn = false
    var width: CGFloat = 76
    var route: RecipesRoute?
    var action: () -> Void = {}

    static let minWidth: CGFloat = 84
    static let spacing: CGFloat = 16

    private var cover: Recipe? {
        collection.filter(library.recipes)
            .sorted { $0.createdAt > $1.createdAt }
            .first { library.hasImage($0.id) }
    }

    var body: some View {
        Button { if let route { openRoute(route) } else { action() } } label: { label }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title), \(count == 1 ? "1 recipe" : "\(count) recipes")")
        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
    }

    private var label: some View {
        VStack(spacing: 4) {
            Group {
                if let cover {
                    RecipeImageView(recipe: cover)
                } else {
                    Image(systemName: symbol)
                        .appFont(.title2)
                        .foregroundStyle(accent)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                }
            }
            .frame(width: width - 8, height: width - 8)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(isOn ? accent : .clear, lineWidth: 3)
            }
            .overlay(alignment: .topTrailing) {
                if count > 0 { badge.padding(6) }
            }
            .padding(.bottom, 2)
            Text(title)
                .appFont(.footnote, weight: isOn ? .semibold : .regular)
                .foregroundStyle(isOn ? .primary : .secondary)
                .lineLimit(1)
        }
        .frame(width: width)
        .opacity(count == 0 && !isOn ? 0.45 : 1)
    }

    private var badge: some View {
        Text(count, format: .number)
            .appFont(.caption, weight: .bold)
            .monospacedDigit()
            .contentTransition(.numericText())
            .foregroundStyle(.white)
            .padding(.horizontal, 6)
            .frame(minWidth: 22, minHeight: 22)
            .background(accent, in: Capsule())
            .shadow(color: .black.opacity(0.15), radius: 2, y: 1)
    }
}

/// Every way to narrow the home, applied as it changes, with the count of what's left.
private struct HomeFilterSheet: View {
    @EnvironmentObject private var library: RecipeLibrary
    @SheetDismiss private var dismiss
    @Binding var filter: HomeFilter
    let ratingStyle: RatingStyle

    private var remaining: Int { filter.apply(library.recipes, style: ratingStyle).count }

    var body: some View {
        NavigationStack {
            ThemedForm {
                if !library.categoryTree.isEmpty {
                    Section("Tags") {
                        ForEach(tagLevels.indices, id: \.self) { level in
                            tagRow(tagLevels[level], showsUncategorized: level == 0)
                                .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 12, trailing: 0))
                        }
                    }
                }
                Section {
                    TimeHistogram(recipes: timeCandidates, filter: filter)
                        .frame(height: 72)
                        .listRowSeparator(.hidden)
                    Slider(value: maxMinutes, in: Double(HomeFilter.timeStep)...Double(HomeFilter.timeLimit), step: Double(HomeFilter.timeStep)) {
                        Text("Maximum time")
                    } minimumValueLabel: {
                        Text(HomeFilter.minutes(HomeFilter.timeStep)).appFont(.caption).foregroundStyle(.secondary)
                    } maximumValueLabel: {
                        Text("Any").appFont(.caption).foregroundStyle(.secondary)
                    }
                    .accessibilityValue(filter.timeTitle)
                } header: {
                    HStack {
                        Text("Total time")
                        Spacer()
                        Text(filter.timeTitle).foregroundStyle(filter.limitsTime ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
                    }
                }
                Section("Show only") {
                    ForEach(QuickFilter.allCases, id: \.self) { quick in
                        Toggle(isOn: Binding(
                            get: { filter.quick.contains(quick) },
                            set: { if $0 { filter.quick.insert(quick) } else { filter.quick.remove(quick) } }
                        )) {
                            Label(quick.title(ratingStyle), systemImage: quick.symbol(ratingStyle))
                        }
                    }
                }
            }
            .safeAreaBar(edge: .bottom) {
                Button { dismiss() } label: {
                    Text(remaining == 0 ? "No Recipes Match" : remaining == 1 ? "Show 1 Recipe" : "Show \(remaining) Recipes")
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.extraLarge)
                .disabled(remaining == 0)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
            .navigationTitle("Filters")
            .navigationSubtitle("\(remaining) of \(library.recipes.count) recipes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Reset") { withAnimation(.snappy) { filter = HomeFilter(query: filter.query) } }
                        .disabled(!filter.isActive)
                }
            }
            .animation(.snappy, value: remaining)
        }
    }

    private var maxMinutes: Binding<Double> {
        Binding(get: { Double(filter.maxMinutes) }, set: { filter.maxMinutes = Int($0) })
    }

    /// The top-level tags, then the subtags of each chosen one.
    private var tagLevels: [[CategoryNode]] {
        var levels = [library.categoryTree]
        while let chosen = levels.last?.first(where: { isOn($0) }), !chosen.children.isEmpty {
            levels.append(chosen.children)
        }
        return levels
    }

    private func isOn(_ node: CategoryNode) -> Bool {
        guard case .category(let path) = filter.scope else { return false }
        return CategoryTree.tag(path, isIn: node.path)
    }

    private func tagRow(_ nodes: [CategoryNode], showsUncategorized: Bool) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 14) {
                ForEach(nodes) { node in
                    let collection = RecipeCollection.category(node.path)
                    TagTile(title: node.name, collection: collection, symbol: node.children.isEmpty ? "tag" : "folder",
                            count: count(in: collection), isOn: isOn(node)) {
                        withAnimation(.snappy) { filter.scope = filter.scope == collection ? parent(of: node) : collection }
                    }
                }
                if showsUncategorized, !RecipeCollection.uncategorized.filter(library.recipes).isEmpty {
                    TagTile(title: RecipeCollection.uncategorized.title, collection: .uncategorized, symbol: RecipeCollection.uncategorized.symbol,
                            count: count(in: .uncategorized), isOn: filter.scope == .uncategorized) {
                        withAnimation(.snappy) { filter.scope = filter.scope == .uncategorized ? .all : .uncategorized }
                    }
                }
            }
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
    }

    private func parent(of node: CategoryNode) -> RecipeCollection {
        let parts = CategoryTree.components(node.path)
        return parts.count > 1 ? .category(parts.dropLast().joined(separator: "/")) : .all
    }

    private func count(in collection: RecipeCollection) -> Int {
        var narrowed = filter
        narrowed.scope = collection
        return narrowed.apply(library.recipes, style: ratingStyle).count
    }

    /// The recipes the other filters leave, so the histogram shows what the time limit would choose from.
    private var timeCandidates: [Recipe] {
        var others = filter
        others.maxMinutes = HomeFilter.timeLimit
        return others.apply(library.recipes, style: ratingStyle)
    }
}

/// How many recipes take each stretch of time, with the time limit's share in the accent color.
private struct TimeHistogram: View {
    @Environment(\.appAccent) private var accent
    let recipes: [Recipe]
    let filter: HomeFilter

    private static let binCount = HomeFilter.timeLimit / HomeFilter.timeStep + 1

    private var bins: [Int] {
        var bins = Array(repeating: 0, count: Self.binCount)
        for minutes in recipes.compactMap(\.totalMinutes) { bins[min(minutes / HomeFilter.timeStep, Self.binCount - 1)] += 1 }
        return bins
    }

    var body: some View {
        let bins = bins
        let tallest = max(bins.max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 3) {
            ForEach(bins.indices, id: \.self) { index in
                let start = index * HomeFilter.timeStep
                let inRange = !filter.limitsTime || start < filter.maxMinutes
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(inRange ? accent : accent.opacity(0.2))
                    .frame(maxWidth: .infinity)
                    .frame(height: max(4, 72 * CGFloat(bins[index]) / CGFloat(tallest)))
            }
        }
        .frame(maxHeight: .infinity, alignment: .bottom)
        .padding(.horizontal, 14)
        .animation(.snappy, value: filter)
        .accessibilityHidden(true)
    }
}

#endif

#if os(iOS)
/// A run of page tiles on Home, two to a row, in the order Settings → Layout gives them.
struct HomePages: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.openRecipesRoute) private var open
    @Environment(\.appAccent) private var accent
    let pages: [HomeSection]

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            ForEach(pages) { page in
                Button { if let route = page.route { open(route) } } label: { tile(page) }
                    .buttonStyle(.plain)
            }
        }
    }

    private func tile(_ page: HomeSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: page.symbol)
                .appFont(.title2)
                .foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(page.title).appFont(.headline).foregroundStyle(.primary)
                Text(detail(page)).appFont(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func detail(_ page: HomeSection) -> String {
        let queued = library.upNext.count
        return switch page {
        case .recipesPage: "\(library.recipes.count) \(library.recipes.count == 1 ? "recipe" : "recipes")"
        case .discoverPage: "Feeds and servers"
        case .planPage: queued == 0 ? "Your week of meals" : "Your week, \(queued) up next"
        case .groceriesPage: "Your shopping list"
        case .drinksPage: "Cocktails and more"
        default: ""
        }
    }
}
#endif

#if os(iOS)
/// Every Home section's heading: the title, and at most one accessory, always a tinted link with a small chevron.
struct HomeSectionHeader: View {
    struct Accessory {
        let title: String
        var symbol = "chevron.right"
        /// Turns the chevron over, for a Show All that's open.
        var turned = false
        var accessibilityLabel: String?
        let action: () -> Void
    }

    let title: String
    var accessory: Accessory?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).appFont(.title3, weight: .semibold).foregroundStyle(.primary).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if let accessory {
                Button(action: accessory.action) {
                    HStack(spacing: 4) {
                        Text(accessory.title)
                        Image(systemName: accessory.symbol)
                            .appFont(.caption, weight: .semibold)
                            .rotationEffect(.degrees(accessory.turned ? 180 : 0))
                    }
                    .appFont(.subheadline, weight: .medium)
                    .foregroundStyle(.tint)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(accessory.accessibilityLabel ?? accessory.title)
            }
        }
    }
}
#endif
