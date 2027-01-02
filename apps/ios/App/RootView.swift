import RecipeKit
import SwiftUI

#if os(iOS)
struct RootView: View {
    @EnvironmentObject private var library: RecipeLibrary
    @AppStorage(AppSettings.Key.tabOrder) private var tabOrderRaw = ""
    @EnvironmentObject private var cook: CookSession
    @EnvironmentObject private var router: AppRouter
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appAccent) private var accent
    @State private var tab: AppSection
    @State private var columns = NavigationSplitViewVisibility.all
    @State private var visit = 0
    @State private var query: String
    @State private var browsing = HomeBrowsing()
    private let showsSmartPlan: Bool
    /// Kept here so folding or unfolding a Duo, which swaps the tab items, keeps the open recipe.
    @State private var recipesPath: [RecipesRoute]
    @State private var otherLibraryPath: [RecipesRoute] = []
    @State private var otherLibraryQuery = ""

    init(
        tab: AppSection = .recipes, searchQuery: String = "", showsSmartPlan: Bool = false,
        recipesPath: [RecipesRoute] = [], recipeSelection: Recipe.ID? = nil, recipesCollection: RecipeCollection = .all,
        browsing: HomeBrowsing? = nil
    ) {
        var path = recipesPath
        if path.isEmpty {
            if recipesCollection != .all { path.append(.collection(recipesCollection)) }
            if let recipeSelection { path.append(.recipe(recipeSelection)) }
        }
        _recipesPath = State(initialValue: path)
        let shown = AppSettings.tabs(UserDefaults.standard.string(forKey: AppSettings.Key.tabOrder) ?? "")
        _tab = State(initialValue: tab == .recipes || tab == .home ? AppSection(shown.first(where: \.isLibrary) ?? .home) : tab)
        _browsing = State(initialValue: browsing ?? HomeBrowsing())
        _query = State(initialValue: searchQuery)
        self.showsSmartPlan = showsSmartPlan
    }

    private var barTabs: [TabItem] {
        AppSettings.tabs(tabOrderRaw)
    }

    private func inBar(_ tab: MainTab) -> Bool { barTabs.contains(TabItem(tab)) }

    /// Where recipes open: the first of Home and Recipes in the sidebar.
    private var librarySection: AppSection { AppSection(barTabs.first(where: \.isLibrary) ?? .home) }

    /// The first library page keeps the shared stack, so links and a folding Duo land there; the second has its own.
    @ViewBuilder
    private var page: some View {
        switch tab {
        case .home, .recipes:
            let primary = tab == librarySection
            RecipesTab(path: primary ? $recipesPath : $otherLibraryPath, query: primary ? $query : $otherLibraryQuery,
                       showsAllRecipes: tab == .recipes)
        case .feeds: FeedStreamTab()
        case .plan: PlanTab(showsSmartPlan: showsSmartPlan)
        case .groceries: GroceriesTab()
        case .settings: SettingsView(inSheet: false)
        }
    }

    private struct PageID: Hashable {
        let section: AppSection
        let visit: Int
    }

    /// Choosing the page that's already open goes back to its top level.
    private func choose(_ section: AppSection?) {
        guard let section else { return }
        guard section == tab else { tab = section; return }
        switch tab {
        case librarySection: recipesPath = []
        case .home, .recipes: otherLibraryPath = []
        default: visit += 1
        }
    }

    /// The iPhone has no tab bar: Home links to every page, and its search sits at the bottom.
    private var usesHomeScreen: Bool { sizeClass != .regular }

    var body: some View {
        Group {
            if usesHomeScreen {
                RecipesTab(path: $recipesPath, query: $query, searchAtBottom: true)
            } else {
                NavigationSplitView(columnVisibility: $columns) {
                    AppSidebar(section: Binding(get: { tab }, set: choose)).tint(accent)
                } detail: {
                    page.id(PageID(section: tab, visit: visit))
                }
                .navigationSplitViewStyle(.balanced)
                // A tint set here would color the toolbar icons too; pages get the accent from the window.
                .tint(nil)
                .environment(\.sidebarVisibility, $columns)
            }
        }
        .environment(browsing)
        .reviewPrompt()
        .toastHost()
        .tagScanSheet()
        .cleanupScanning()
        .cookModeCover(cook)
        .onChange(of: tabOrderRaw) { keepTabShown() }
        .onChange(of: sizeClass) { keepTabShown() }
        .onChange(of: router.destination, initial: true) { _, destination in
            guard let destination else { return }
            let target: MainTab = switch destination {
            case .plan: .plan
            case .groceries: .groceries
            case .feeds: .feeds
            }
            if usesHomeScreen { recipesPath = [Self.route(target)] }
            else if inBar(target) { tab = AppSection(target) }
            else {
                tab = librarySection
                // Discover may be hidden from the sidebar; a friend's cookbook still opens.
                recipesPath = [router.cookbook.map { .cookbook($0) } ?? Self.route(target)]
                router.cookbook = nil
            }
            router.destination = nil
        }
        .onChange(of: router.recipeID, initial: true) { _, id in
            if id != nil { tab = librarySection }
        }
        .onChange(of: router.editsKitchen, initial: true) { _, edits in
            guard edits, !usesHomeScreen else { return }
            if librarySection == .home { recipesPath = [] } else { otherLibraryPath = [] }
            tab = .home
        }
        .onChange(of: router.feedPost, initial: true) { _, entry in
            guard let entry else { return }
            if !usesHomeScreen, inBar(.feeds) { tab = .feeds; return }
            tab = librarySection
            recipesPath = [.feedPost(entry)]
            router.feedPost = nil
        }
        .onChange(of: router.reminder, initial: true) { _, kind in
            switch kind {
            case .logDinner, .planWeek:
                if usesHomeScreen { recipesPath = [.plan] } else if inBar(.plan) { tab = .plan }
            case .addRecipe: tab = librarySection
            case nil: break
            }
        }
    }

    static func route(_ page: MainTab) -> RecipesRoute {
        switch page {
        case .feeds: .feeds
        case .plan: .plan
        case .groceries: .groceries
        }
    }

    /// A page taken out of the sidebar falls back to the library.
    private func keepTabShown() {
        let shown = switch tab {
        case .settings: sizeClass == .regular
        default: barTabs.map { AppSection($0) }.contains(tab)
        }
        if !shown { tab = librarySection }
    }
}
#endif

#if os(iOS)
struct RecipesTab: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var localPath: [RecipesRoute] = []
    @State private var selection: Recipe.ID?
    @FocusState private var isTyping: Bool
    /// Stays on until the search is cancelled, so scrolling (which drops the keyboard) keeps the results.
    @State private var isSearchOpen = false
    @Binding private var query: String
    private let sharedPath: Binding<[RecipesRoute]>?
    private let root: RecipesRoute?
    private var showsAllRecipes = false
    private var searchAtBottom = false

    init(root: RecipeCollection) {
        self.init(root: .collection(root))
    }

    init(root: RecipesRoute) {
        self.root = root
        sharedPath = nil
        _query = .constant("")
    }

    init(path: Binding<[RecipesRoute]>, query: Binding<String>, showsAllRecipes: Bool = false, searchAtBottom: Bool = false) {
        root = nil
        sharedPath = path
        _query = query
        self.showsAllRecipes = showsAllRecipes
        self.searchAtBottom = searchAtBottom
    }

    private var searchPlacement: SearchFieldPlacement {
        #if os(iOS)
        // Automatic puts an iPhone's search field in the bottom toolbar.
        sizeClass == .regular || searchAtBottom ? .automatic : .navigationBarDrawer(displayMode: .always)
        #else
        .automatic
        #endif
    }

    private var path: [RecipesRoute] {
        get { sharedPath?.wrappedValue ?? localPath }
        nonmutating set { if let sharedPath { sharedPath.wrappedValue = newValue } else { localPath = newValue } }
    }

    /// Home, then a collection or category, then a recipe, each pushed onto one stack. On iPad the first two are grids and a recipe fills the screen.
    var body: some View {
        NavigationStack(path: sharedPath ?? $localPath) {
            Group {
                if let root { destination(root) }
                else {
                    RecipesHomeView(selection: $selection, query: query, showsQuickFilters: isSearchOpen || isTyping || !query.isEmpty,
                                    searchFieldAtBottom: searchAtBottom && isTyping, keyboardIsUp: isTyping,
                                    showsAllRecipes: showsAllRecipes, isTabRoot: true, showsPages: searchAtBottom,
                                    addsBesideSearch: searchAtBottom) { isTyping = false }
                        .searchable(text: $query, isPresented: $isSearchOpen, placement: searchPlacement, prompt: "Search")
                        #if os(iOS)
                        .searchToolbarBehavior(searchAtBottom ? .minimize : .automatic)
                        #endif
                        .searchFocused($isTyping)
                }
            }
            .navigationDestination(for: RecipesRoute.self) { destination($0) }
        }
        .recipeZoomScope()
        .environment(\.openRecipesRoute) { path.append($0) }
        .onChange(of: selection) { _, id in
            guard let id else { return }
            isTyping = false
            path.append(.recipe(id))
            selection = nil
        }
        .onChange(of: router.recipeID, initial: true) { _, id in
            guard let id else { return }
            path = [.recipe(id)]
            router.recipeID = nil
        }
        .onChange(of: router.reminder, initial: true) { _, kind in
            if kind == .addRecipe { path = [] }
        }
    }

    private func destination(_ route: RecipesRoute) -> some View {
        RecipesRouteDestination(route: route, selection: $selection) { path.append($0) }
    }
}

#endif

/// Every recipe, searchable the same way as Home: Add at the bottom left and search at the bottom right on iPhone.
struct AllRecipesPage: View {
    @Binding var selection: Recipe.ID?

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    @State private var query = ""
    @State private var isSearchOpen = false
    @FocusState private var isTyping: Bool

    private var searchAtBottom: Bool { sizeClass != .regular }

    var body: some View {
        RecipesHomeView(selection: $selection, query: query, showsQuickFilters: isSearchOpen || isTyping || !query.isEmpty,
                        searchFieldAtBottom: searchAtBottom && isTyping, keyboardIsUp: isTyping,
                        showsAllRecipes: true, addsBesideSearch: searchAtBottom) { isTyping = false }
            .searchable(text: $query, isPresented: $isSearchOpen, prompt: "Search Recipes")
            .searchToolbarBehavior(searchAtBottom ? .minimize : .automatic)
            .searchFocused($isTyping)
    }
    #else
    var body: some View { RecipesHomeView(selection: $selection, showsAllRecipes: true) }
    #endif
}

/// Where a pushed `RecipesRoute` lands, in any stack that pushes them.
struct RecipesRouteDestination: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @EnvironmentObject private var router: AppRouter
    let route: RecipesRoute
    @Binding var selection: Recipe.ID?
    let push: (RecipesRoute) -> Void

    var body: some View {
        // Pages pushed inside an iPad's split view don't inherit this from around the stack.
        page.environment(\.openRecipesRoute, push)
    }

    @ViewBuilder
    private var page: some View {
        switch route {
        case .collection(let collection):
            RecipeListView(collection: .constant(collection), selection: $selection)
        case .recipe(let id):
            if let recipe = library.recipe(id: id) { RecipeDetailView(recipe: recipe).id(id) } else { RemovedRecipe() }
        case .tag(let path):
            ShelfPage(path: path, selection: $selection).id(path)
        case .allRecipes:
            AllRecipesPage(selection: $selection)
        case .feeds:
            DiscoverPage()
        case .cookbook(let id):
            DiscoverPage(selected: .cookbook(id))
        case .drinks:
            DrinksView()
        case .drink(let id):
            DrinkPage(drinks: DrinksController(), id: id)
        case .feedPost(let entry):
            FoundRecipePage(found: FoundRecipe(entry: entry, feed: library.feeds.first { loader.states[$0.url]?.entries?.contains { $0.id == entry.id } == true }))
        case .plan:
            MealBoardView { push(.recipe($0)) }
                .navigationTitle("Plan")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
        case .groceries:
            GroceriesView(layout: .combined)
        }
    }
}

/// A recipe that's gone, as when its saving was undone: goes back to where it was opened from.
private struct RemovedRecipe: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Color.clear
            .themedCanvas()
            .onChange(of: library.isLoaded, initial: true) { _, isLoaded in if isLoaded { dismiss() } }
    }
}

#if os(iOS)
struct PlanTab: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter
    @State private var path: [UUID] = []
    var showsSmartPlan = false

    var body: some View {
        NavigationStack(path: $path) {
            MealBoardView(open: { path.append($0) }, showsSmartPlan: showsSmartPlan)
                .navigationTitle("Plan")
                .navigationBarTitleDisplayMode(.inline)
                .navigationDestination(for: UUID.self) { id in
                    if let recipe = library.recipe(id: id) {
                        RecipeDetailView(recipe: recipe)
                    }
                }
        }
        .recipeZoomScope()
        .onChange(of: router.reminder, initial: true) { _, kind in
            if kind == .logDinner || kind == .planWeek { router.reminder = nil }
        }
    }
}

struct GroceriesTab: View {
    @EnvironmentObject private var router: AppRouter
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        NavigationStack {
            if sizeClass == .regular {
                GroceriesBoard()
            } else {
                GroceriesView(layout: .combined)
            }
        }
    }
}
#endif

/// To buy beside completed, for screens wide enough to show both; on an unfolded Duo the fold divides them.
struct GroceriesBoard: View {
    var body: some View {
        GeometryReader { geometry in
            let fold = geometry.verticalFold
            HStack(spacing: 0) {
                GroceriesView(layout: .toBuy, embedded: true)
                    .frame(width: fold?.minX)
                if let fold {
                    Color.clear.frame(width: fold.width)
                } else {
                    Divider()
                }
                GroceriesView(layout: .completed, embedded: true)
            }
        }
        .navigationTitle("Groceries")
        .toolbar { GroceriesMenu() }
    }
}

#if os(macOS)
struct RootView: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var cook: CookSession
    @EnvironmentObject private var router: AppRouter
    @AppStorage(AppSettings.Key.tabOrder) private var tabOrderRaw = ""

    @State private var section: AppSection?
    @State private var path: [RecipesRoute]
    @State private var selection: Recipe.ID?
    @State private var query = ""
    @State private var browsing = HomeBrowsing()
    @State private var columns = NavigationSplitViewVisibility.automatic

    init(section: AppSection? = nil, selection: Recipe.ID? = nil) {
        _section = State(initialValue: section)
        _path = State(initialValue: selection.map { [.recipe($0)] } ?? [])
    }

    private var tabs: [TabItem] { AppSettings.tabs(tabOrderRaw) }
    private var librarySection: AppSection { AppSection(tabs.first(where: \.isLibrary) ?? .home) }
    private var shownSection: AppSection { section ?? librarySection }

    /// The sidebar picks a page; whatever opens from it fills the rest of the window.
    var body: some View {
        NavigationSplitView(columnVisibility: $columns) {
            AppSidebar(section: Binding(get: { shownSection }, set: choose))
        } detail: {
            if shownSection == .settings {
                SettingsView(inSheet: false)
            } else {
                NavigationStack(path: $path) {
                    searchableRoot
                        .navigationDestination(for: RecipesRoute.self) { route in
                            RecipesRouteDestination(route: route, selection: $selection) { path.append($0) }
                        }
                }
            }
        }
        .environment(browsing)
        .environment(\.openRecipesRoute) { path.append($0) }
        .searchable(text: $query, placement: .toolbar, prompt: "Search")
        .onChange(of: router.showsSettings) { _, shows in
            guard shows else { return }
            choose(.settings)
            router.showsSettings = false
        }
        .onChange(of: router.editsKitchen) { _, edits in
            if edits, shownSection != .home || !path.isEmpty { choose(.home) }
        }
        .onChange(of: tabOrderRaw) {
            switch shownSection {
            case .settings: break
            default: if !tabs.map({ AppSection($0) }).contains(shownSection) { choose(librarySection) }
            }
        }
        .onChange(of: selection) { _, id in
            guard let id else { return }
            path.append(.recipe(id))
            selection = nil
        }
        .panelHost(sidebar: $columns)
        .frame(minWidth: 720, minHeight: 480)
        .toastHost()
        .tagScanSheet()
        .cleanupScanning()
        .cookModeCover(cook)
        .onChange(of: router.destination, initial: true) { _, destination in
            guard let destination else { return }
            let page = AppSection(destination)
            if tabs.map({ AppSection($0) }).contains(page) {
                choose(page)
            } else {
                choose(librarySection)
                path = [router.cookbook.map { .cookbook($0) } ?? (destination == .plan ? .plan : destination == .groceries ? .groceries : .feeds)]
                router.cookbook = nil
            }
            router.destination = nil
        }
        .onChange(of: router.recipeID, initial: true) { _, id in
            guard let id else { return }
            section = librarySection
            path = [.recipe(id)]
            router.recipeID = nil
        }
        .onChange(of: router.reminder, initial: true) { _, kind in
            switch kind {
            case .logDinner, .planWeek:
                open(.plan)
                router.reminder = nil
            case .addRecipe: choose(librarySection)
            case nil: break
            }
        }
    }

    private func choose(_ new: AppSection?) {
        guard let new else { return }
        section = new
        path = []
    }

    private func open(_ page: AppSection) {
        if tabs.map({ AppSection($0) }).contains(page) { choose(page) }
    }

    /// Like Calendar, a search lists its results in a column at the window's trailing edge, from any page.
    private var searchableRoot: some View {
        let isSearching = !query.trimmingCharacters(in: .whitespaces).isEmpty
        return HStack(spacing: 0) {
            sectionRoot
                .frame(minWidth: 0, maxWidth: .infinity)
                .environment(\.windowSearchIsShowing, isSearching)
            if isSearching {
                Divider()
                RecipeSearchResults(query: query) { path.append(.recipe($0)) }
                    .frame(minWidth: 0, idealWidth: 340, maxWidth: 340)
                    .accessibilityIdentifier("search.results")
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: query.isEmpty)
    }

    @ViewBuilder
    private var sectionRoot: some View {
        switch shownSection {
        case .home: RecipesHomeView(selection: $selection, isTabRoot: true)
        case .recipes: AllRecipesPage(selection: $selection)
        case .feeds: DiscoverPage()
        case .plan: MealBoardView { path.append(.recipe($0)) }.navigationTitle("Plan")
        case .groceries: GroceriesBoard()
        case .settings: EmptyView()
        }
    }
}
#endif
