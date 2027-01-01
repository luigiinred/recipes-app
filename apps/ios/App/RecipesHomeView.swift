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
        case .videos: recipe.video != nil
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

    /// The pages on top. Chosen once and kept while someone looks, so nothing moves under them.
    var highlights: Highlights?
    var kitchenPage: Highlights.Kind?
    @ObservationIgnored var chosenAt: Date?
    @ObservationIgnored var leftAt: Date?
    /// Where the Kitchen was left. Searching takes its place, so it can't keep these itself.
    @ObservationIgnored var kitchenOffset: CGFloat = 0
    /// Which of today's meals is on top, when someone chose one.
    var kitchenMeal: Meal?
    /// The suggestion on top, kept while recipes are still arriving.
    var kitchenIdea: UUID?
    /// The bar's buttons sit over the editor then, not over the dish.
    var editsBeside = false
    /// The day chosen in the week, as a `DayKey`.
    var kitchenDay: String?
}

/// The top of the Recipes tab (and the Search tab, with its query): every recipe, narrowed and sorted from the navigation bar.
struct RecipesHomeView: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter
    @EnvironmentObject private var discover: DiscoverController
    @EnvironmentObject private var mealie: MealieSyncController
    @State private var refreshNote: String?
    @AppStorage(AppSettings.Key.ratingStyle) private var ratingStyleRaw = RatingStyle.favorites.rawValue
    @AppStorage(AppSettings.Key.homeSort) private var savedSort = RecipeSort.recent
    @AppStorage(AppSettings.Key.defaultSort) private var defaultSort = RecipeSort.recent
    @AppStorage(AppSettings.Key.remembersSort) private var remembersSort = true
    @AppStorage(AppSettings.Key.quickChips) private var quickChipsRaw = QuickChip.raw(QuickChip.defaults)
    @AppStorage(AppSettings.Key.homeSections) private var homeSectionsRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenHomeSectionsRaw = ""
    @AppStorage(AppSettings.Key.recentlyViewed) private var recentlyViewedRaw = ""
    @AppStorage(AppSettings.Key.drinksEnabled) private var drinksEnabled = false
    @AppStorage(AppSettings.Key.dismissedHomeCards) private var dismissedCardsRaw = ""
    @AppStorage(AppSettings.Key.tabOrder) private var hiddenTabsRaw = ""
    @State private var online = OnlineRecipeSearch()
    @StateObject private var drinkLookup = DrinksController()
    @State private var drinkMatches: [CocktailSummary] = []
    #if os(iOS)
    @State private var keyboardShown = false
    #else
    private let keyboardShown = false
    #endif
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

    private var ratingStyle: RatingStyle { RatingStyle(rawValue: ratingStyleRaw) ?? .favorites }
    private var isRegular: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        true
        #endif
    }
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

    private var recentPicks: [HeroPick] {
        RecentlyOpened(rawValue: recentlyViewedRaw).ids.compactMap(library.recipe(id:)).map { HeroPick(recipe: $0, kicker: "Recently Viewed") }
    }

    /// A pick with no recipe behind it is a note in Up Next or a meal typed into the plan.
    private func openPick(_ id: UUID) {
        if library.recipe(id: id) != nil { selection = id }
        else if let note = library.upNextNotes.first(where: { $0.id == id }) { freeTextItem = .note(note) }
        else if let entry = library.mealPlan.first(where: { $0.id == id && $0.recipeID == nil }) { freeTextItem = .entry(entry) }
        else { router.destination = .plan }
    }

    private var title: String {
        guard filter.scope == .all else { return filter.scope.title }
        if isHome { return "Kitchen" }
        return showsAllRecipes ? "Recipes" : "My Recipes"
    }

    var body: some View {
        Group {
            if isHome {
                kitchen
            } else if library.recipes.isEmpty {
                EmptyLibraryView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isRegular || !query.isEmpty {
                // Not a List: it would lift a whole shelf when one of its cards is pressed and held.
                grid
            } else {
                list
            }
        }
        .themedCanvas()
        // The Kitchen says its name to VoiceOver, back buttons and the sidebar only.
        .navigationTitle(isHome || titleInBar ? title : "")
        .navigationSubtitle(titleInBar && !isHome ? Self.countText(items.count) : "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar(removing: isHome ? .title : nil)
        .kitchenMenu(isHome)
        .recipeActions(selection: $selection, addsAtTrailing: isHome, addsBesideSearch: addsBesideSearch, movesUpWhenShort: isHome)
        .task(id: onlineQuery) { await searchOnline() }
        .task(id: drinksEnabled ? onlineQuery : "") { await searchDrinks() }
        #if os(iOS)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in keyboardShown = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in keyboardShown = false }
        #endif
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
        .sheet(item: $freeTextItem) { FreeTextSheet(item: $0) { selection = $0 } }
        .sheet(item: $editing) { recipe in
            RecipeEditorView(recipe: recipe) { saved, image, steps in Task { await library.save(saved, image: image, steps: steps) } }
        }
    }

    /// One tag's recipes, or all of them, without shelves among them.
    private var list: some View {
        let items = items
        return List(selection: $selection) {
            Section {
                header(count: items.count)
                    .listRowInsets(EdgeInsets(top: 8, leading: margin, bottom: 12, trailing: margin))
                    .listRowSeparator(.hidden)
                    .themedRow()
                if showsTags {
                    tagsRow
                        .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: Self.sectionGap, trailing: 0))
                        .listRowSeparator(.hidden)
                        .themedRow()
                }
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
                if items.isEmpty, showsNoMatches { noMatches.listRowSeparator(.hidden).themedRow() }
            }
            .listSectionSeparator(.hidden)
        }
        .listStyle(.plain)
        .scrollDismissesKeyboard(.immediately)
        .onScrollPhaseChange { _, phase in if phase == .interacting { onScroll?() } }
        .refreshable { await refresh() }
        .refreshNote(refreshNote)
        .animation(.snappy, value: items.map(\.id))
    }

    private var kitchen: some View {
        KitchenView(sections: sections, margin: margin, openEntry: { freeTextItem = .entry($0) }, open: openPick, refresh: refresh, recipeMenu: recipeMenu) { section, margin in
            kitchenSection(section, margin: margin)
        }
        .refreshNote(refreshNote)
        .reviewPromptInset()
    }

    private var grid: some View {
        let items = items
        return ScrollView {
            VStack(alignment: .leading, spacing: Self.sectionGap) {
                // While searching on iPhone the shelves carry their own titles, My Recipes among them.
                if isRegular || query.isEmpty { header(count: items.count).padding(.horizontal, margin) }
                if showsTags { tagsRow }
                results(items)
            }
            .padding(.vertical, isRegular ? 16 : 8)
        }
        .scrollDismissesKeyboard(.immediately)
        .onScrollPhaseChange { _, phase in if phase == .interacting { onScroll?() } }
        .refreshable { await refresh() }
        .refreshNote(refreshNote)
        .animation(.snappy, value: items.map(\.id))
        .swipeActionsOutsideLists()
    }

    /// Searching on iPhone, results come in App Store–style shelves: yours first, then each place online.
    private func searchShelf(_ items: [Recipe]) -> some View {
        RowShelf(title: "My Recipes", margin: margin, items: items) { recipe in
            Button { selection = recipe.id } label: { RecipeRow(recipe: recipe) }
                .buttonStyle(.plain)
                .draggable(RecipeDragItem(id: recipe.id))
                .contextMenu { recipeMenu(recipe) }
        }
    }

    @ViewBuilder
    private func kitchenSection(_ section: HomeSection, margin: CGFloat) -> some View {
        switch section {
        case .recent:
            if !recentPicks.isEmpty { recentShelf(margin: margin) }
        case .tags:
            if showsTags { tagsRow }
        case .discover:
            if !discover.sources.isEmpty { discoverSection.padding(.horizontal, margin) }
        case .feeds where !library.feeds.isEmpty:
            feedsRow
        case .drinks:
            if drinksEnabled, !library.favoriteDrinks.isEmpty { drinksRow }
        case .recipes where !library.recipes.isEmpty:
            VStack(alignment: .leading, spacing: KitchenSpace.heading) {
                recipesHeader.padding(.horizontal, margin)
                cards(Array(items.prefix(Self.homeRecipeLimit)))
            }
        default:
            if let empty = emptyCard(section) { empty.padding(.horizontal, margin) }
        }
    }

    private func cards(_ items: [Recipe]) -> some View {
        GridSection(title: nil, minimum: 260, spacing: isRegular ? 24 : 32) {
            ForEach(items) { recipe in
                Button { selection = recipe.id } label: { RecipeCard(recipe: recipe) }
                    .buttonStyle(.plain)
                    .recipeSwipeActions(for: recipe)
                    .draggable(RecipeDragItem(id: recipe.id))
                    .contextMenu { recipeMenu(recipe) }
            }
        }
        .padding(.horizontal, margin)
    }

    @ViewBuilder
    private func results(_ items: [Recipe]) -> some View {
        if !isRegular, !query.isEmpty {
            if !items.isEmpty { searchShelf(items) }
        } else {
            cards(items)
        }
        if !drinkMatches.isEmpty { DrinkSearchShelf(query: onlineQuery, drinks: drinkMatches, controller: drinkLookup, margin: margin) }
        if items.isEmpty, showsNoMatches { noMatches }
        if !query.isEmpty, !discover.sources.isEmpty { DiscoverSearchMatches(query: query).padding(.horizontal, margin) }
        if !onlineQuery.isEmpty { onlineGrid }
    }

    private func recentShelf(margin: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            SectionHeader(title: HomeSection.recent.title).padding(.horizontal, margin)
            HeroCarousel(picks: recentPicks, margin: margin) { openPick($0) } actions: { recipeMenu($0) }
        }
    }

    private func shows(_ tab: MainTab) -> Bool { !AppSettings.hiddenTabs(hiddenTabsRaw).contains(tab) }

    /// What a Home section says when it has nothing to show yet, and where its tap leads.
    private func emptyCard(_ section: HomeSection) -> AnyView? {
        guard isHome, !dismissedCardsRaw.split(separator: ",").contains(Substring(section.rawValue)) else { return nil }
        switch section {
        case .upNext where shows(.plan):
            return AnyView(emptyCard(section, symbol: "text.line.first.and.arrowtriangle.forward", heading: "Line up what to cook",
                                     message: "Swipe a recipe left, or use its ⋯ menu, to add it to Up Next. Planning it takes it off.") { openRoute(.plan) })
        case .favorites where !library.recipes.isEmpty:
            return AnyView(emptyCard(section, symbol: "heart", heading: "Keep your favorites close",
                                     message: "Long-press a recipe, or use its ⋯ menu, and choose Favorite.", action: nil))
        case .feeds where library.feeds.isEmpty:
            return AnyView(emptyCard(section, symbol: "dot.radiowaves.up.forward", heading: "Follow recipe sites",
                                     message: "Discover blogs, magazines and YouTube channels and see their newest recipes here.") { openRoute(.feeds) })
        default:
            return nil
        }
    }

    private func emptyCard(_ section: HomeSection, symbol: String, heading: String, message: String, action: (() -> Void)?) -> some View {
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            sectionTitle(section.title)
            InlineAlert(symbol: symbol, title: heading, message: message, action: action) {
                dismissedCardsRaw = (dismissedCardsRaw.split(separator: ",").map(String.init) + [section.rawValue]).joined(separator: ",")
            }
        }
    }

    private var discoverSection: some View {
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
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
        return VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            SectionHeader(title: "Tags", accessory: pages.count > 1
                ? .init(title: tagsExpanded ? "Show Less" : "Show All", symbol: "chevron.down", turned: tagsExpanded,
                        accessibilityLabel: tagsExpanded ? "Show Fewer Tags" : "Show All Tags") { toggleTags() }
                : nil)
            .categoryRootDrop()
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

    private var drinksRow: some View {
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            SectionHeader(title: HomeSection.drinks.title,
                              accessory: .init(title: "View All", accessibilityLabel: "View All Drinks") { openRoute(.drinks) })
                .padding(.horizontal, margin)
            HomeDrinksShelf(margin: margin, cardWidth: isRegular ? 300 : 260)
        }
    }

    private var feedsRow: some View {
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            SectionHeader(title: HomeSection.feeds.title,
                              accessory: .init(title: "View All", accessibilityLabel: "View All Feeds") { openRoute(.feeds) })
                .padding(.horizontal, margin)
            FeedShelf(margin: margin, cardWidth: isRegular ? 300 : 260)
        }
    }

    private func sectionTitle(_ text: String) -> some View {
        SectionHeader(title: text)
    }

    private var recipesHeader: some View {
        SectionHeader(title: "Recipes", accessory: .init(title: "View All", accessibilityLabel: "View All Recipes") { openRoute(.allRecipes) })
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
        return TagTile(title: node.name, collection: collection,
                       count: count(in: collection), isOn: isWithin(node), width: tagWidth, route: .tag(node.path))
            .categoryDragAndDrop(node.path, axis: .horizontal)
            .frame(width: tagWidth)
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

    static func countText(_ count: Int) -> String { count == 1 ? "1 recipe" : "\(count) recipes" }

    /// The page title sits here; once it scrolls under the bar, the bar shows it instead.
    private func header(count: Int) -> some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .displayTitle()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                countLabel(count)
            }
            Spacer(minLength: 0)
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

    /// Online results stand in for "No results" until they're in and there are none.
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
            EmptyStateView(symbol: "magnifyingglass", title: "No results for “\(onlineQuery)”", message: "Nothing in your recipes or online matches.") {
                SearchTheWebLink(query: onlineQuery, inList: !isRegular)
            }
            .frame(maxWidth: .infinity)
        } else if !filter.isActive, !query.isEmpty {
            EmptyStateView.search(query).frame(maxWidth: .infinity)
        } else {
            filteredOut
        }
    }

    private var filteredOut: some View {
        EmptyStateView(symbol: "line.3.horizontal.decrease.circle", title: "No matches", message: "No recipes match these filters.") {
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

/// A row of photo cards with half of the next one showing, so it's clear there are more to swipe to.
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
                HStack(alignment: .top, spacing: TagTile.spacing) {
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
        RecipePictureCard(recipe: pick.recipe) { _ in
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

/// A tag as a tile: a photo from the newest recipe in it that has one, or a food on paper, badged with how many recipes choosing it shows.
struct TagTile: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.appAccent) private var accent
    @Environment(\.openRecipesRoute) private var openRoute
    let title: String
    let collection: RecipeCollection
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

    private var food: Food {
        FoodMatcher.food(forShelf: title) ?? collection.filter(library.recipes).min { $0.createdAt < $1.createdAt }.map(FoodMatcher.match) ?? .bowl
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
                    PaperPicture(food: food, scale: 0.88)
                }
            }
            .frame(width: width - 8, height: width - 8)
            .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Radius.medium, style: .continuous)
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
            .foregroundStyle(cover == nil ? AnyShapeStyle(food.paper.fill) : AnyShapeStyle(.white))
            .padding(.horizontal, 6)
            .frame(minWidth: 22, minHeight: 22)
            .background(cover == nil ? AnyShapeStyle(food.paper.label) : AnyShapeStyle(accent), in: Capsule())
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
                Section("Show Only") {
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
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .close) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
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
                    TagTile(title: node.name, collection: collection,
                            count: count(in: collection), isOn: isOn(node)) {
                        withAnimation(.snappy) { filter.scope = filter.scope == collection ? parent(of: node) : collection }
                    }
                }
                if showsUncategorized, !RecipeCollection.uncategorized.filter(library.recipes).isEmpty {
                    TagTile(title: RecipeCollection.uncategorized.title, collection: .uncategorized,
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
