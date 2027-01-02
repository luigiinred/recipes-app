import RecipeKit
import SwiftUI

/// Recipes you don't have, from everything you follow, newest day first. Each has its maker's name and a plus.
struct DiscoverPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @EnvironmentObject private var discover: DiscoverController
    @EnvironmentObject private var router: AppRouter
    @Environment(\.openRecipesRoute) private var openRoute
    @Environment(\.referenceDate) private var referenceDate
    @Environment(\.dynamicTypeSize) private var typeSize
    @AppStorage(AppSettings.Key.feedLayout) private var layout = FeedLayout.grouped
    @AppStorage(AppSettings.Key.feedShowViewed) private var showViewed = false
    @AppStorage(AppSettings.Key.drinksEnabled) private var drinksEnabled = false
    @State private var selected: DiscoverName
    /// Posts viewed before this visit. One viewed during it stays where it is until you leave.
    @State private var hidden: Set<String>?
    /// The names in the order they had when the page opened.
    @State private var order: [DiscoverName]?
    @State private var category = RecipeCollection.all
    @State private var titleInBar = false
    @State private var isShort = false
    @State private var findingSites = false
    #if os(iOS)
    @State private var query: String
    @State private var isSearchOpen = false
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    private let search: FoundSearch?

    init(selected: DiscoverName = .all, query: String = "", search: FoundSearch? = nil) {
        _selected = State(initialValue: selected)
        #if os(iOS)
        _query = State(initialValue: query)
        #endif
        self.search = search
    }

    private var followsNobody: Bool { library.feeds.isEmpty && discover.sources.isEmpty }

    var body: some View {
        Group {
            if followsNobody, library.isLoaded { FindSitesPage(isStart: true) } else { searchable }
        }
        .calmsMotion()
    }

    // MARK: Search

    @ViewBuilder
    private var searchable: some View {
        #if os(iOS)
        let besideSearch = sizeClass != .regular
        content
            .recipeActions(selection: opened, addsAtTrailing: true, addsBesideSearch: besideSearch)
            .searchable(text: $query, isPresented: $isSearchOpen, prompt: "Search")
            .searchToolbarBehavior(besideSearch ? .minimize : .automatic)
        #else
        content
        #endif
    }

    private var opened: Binding<Recipe.ID?> { Binding { nil } set: { if let id = $0 { openRoute(.recipe(id)) } } }

    private var isSearching: Bool {
        #if os(iOS)
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        #else
        false
        #endif
    }

    @ViewBuilder
    private var content: some View {
        #if os(iOS)
        if isSearching {
            ScrollView {
                RecipeSearchList(query: query, mine: matches, search: search) { openRoute(.recipe($0)) } menu: { RecipeQuickActions(recipe: $0) }
                    .padding(.vertical, 8)
            }
            .themedCanvas()
            .navigationTitle("Search")
            .navigationBarTitleDisplayMode(.inline)
        } else {
            page
        }
        #else
        page
        #endif
    }

    #if os(iOS)
    private var matches: [Recipe] {
        library.recipes.filter { $0.matches(query) }.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }
    #endif

    // MARK: The page

    private var page: some View {
        Group {
            if layout == .swipe, !library.feeds.isEmpty, selected == .all {
                OneAtATime(hidden: hiddenPosts, refresh: refresh)
                    .safeAreaInset(edge: .top, spacing: 0) {
                        // Touching the safe area, a sideways scroll view insets its content by the bar's height.
                        names(margin: 20).padding(.top, 1).padding(.bottom, 8)
                            .background(.background, ignoresSafeAreaEdges: [.top, .horizontal])
                    }
            } else {
                GeometryReader { space in arranged(space) }
            }
        }
        .themedCanvas()
        .navigationTitle(titleInBar || isShort || layout == .swipe ? "Discover" : "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar { ToolbarItem(placement: .primaryAction) { more } }
        .navigationDestination(isPresented: $findingSites) { FindSitesPage() }
        .onAppear { if hidden == nil { hidden = loader.viewed.ids } }
        .onChange(of: selected) { category = .all }
        .onChange(of: router.cookbook, initial: true) { _, id in
            guard let id, discover.sources.contains(where: { $0.id == id }) else { return }
            selected = .cookbook(id)
            router.cookbook = nil
        }
        .onChange(of: discover.sources.map(\.id)) { keepSelection() }
        .onChange(of: library.feeds.map(\.url)) { keepSelection() }
        .task(id: library.feeds.map(\.id)) {
            await loader.loadAll(library.feeds)
            if !Task.isCancelled, order == nil { order = sortedNames }
        }
    }

    @ViewBuilder
    private func arranged(_ space: GeometryProxy) -> some View {
        let all = shownDays
        let shape = Shape(size: space.size, fold: space.verticalFold, isLargeText: typeSize.isAccessibilitySize)
        let days = shape == .wide || shape == .short ? FoundDay.filling(all, to: 4) : all
        if case .split(let left, let gap) = shape {
            HStack(alignment: .top, spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        title
                        if let day = days.first, let lead = day.lead { FoundLead(found: lead).id(lead.id) }
                        else if isLoading(days) { LeadSkeleton() }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                .scrollBounceBehavior(.basedOnSize)
                .fruitRefreshable { await refresh() }
                .frame(width: left)
                Color.clear.frame(width: gap)
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        names(margin: 20).padding(.bottom, 8)
                        rest(days, shape: shape, size: CGSize(width: space.size.width - left - gap, height: space.size.height), leadElsewhere: true)
                    }
                    .padding(.bottom, 24)
                }
                .fruitRefreshable { await refresh() }
                .frame(maxWidth: .infinity)
            }
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if shape != .short { title.padding(.horizontal, shape.margin) }
                    names(margin: shape.margin).padding(.top, shape == .short ? 0 : 4)
                        .padding(.bottom, selected == .all ? (shape == .short ? 12 : KitchenSpace.top - 4) : 16)
                    rest(days, shape: shape, size: space.size, leadElsewhere: false)
                }
                .padding(.top, shape == .short ? 0 : 8)
                .padding(.bottom, 24)
            }
            .fruitRefreshable { await refresh() }
            .onChange(of: shape == .short, initial: true) { isShort = $1 }
        }
    }

    /// How the page is laid out at this width.
    private enum Shape: Equatable {
        case single, medium, wide
        /// A phone on its side: the title is in the bar, and the lead has rows beside it.
        case short
        /// An unfolded Duo: the lead on the left page and the rest on the right, so nothing crosses the fold.
        case split(left: CGFloat, gap: CGFloat)

        init(size: CGSize, fold: CGRect?, isLargeText: Bool) {
            if isLargeText { self = .single }
            else if let fold { self = .split(left: fold.minX, gap: fold.width) }
            else if size.height < 500, size.width >= 600 { self = .short }
            else if size.width >= 900 { self = .wide }
            else { self = size.width >= 600 ? .medium : .single }
        }

        var isSplit: Bool { if case .split = self { true } else { false } }
        var margin: CGFloat { self == .wide || self == .medium ? 28 : 20 }
    }

    private var title: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("Discover").displayTitle().accessibilityAddTraits(.isHeader)
            let count = newPosts.count
            if count > 0 {
                Text("\(count) new").appFont(.body).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
            }
        }
        .lineLimit(1)
        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView).maxY < 0 } action: { titleInBar = $0 }
    }

    private func names(margin: CGFloat) -> some View {
        DiscoverNames(items: nameItems, selected: $selected, margin: margin, showsDrinks: drinksEnabled) { AnyView(nameMenu($0)) }
    }

    @ViewBuilder
    private func rest(_ days: [FoundDay], shape: Shape, size: CGSize, leadElsewhere: Bool) -> some View {
        switch selected {
        case .cookbook(let id):
            if let catalog = discover.catalog(for: id) {
                CookbookRecipes(catalog: catalog, category: $category, unfollow: { unfollow(.cookbook(id)) }).padding(.horizontal, shape.margin).id(id)
            }
        case .site(let url):
            SiteRecipes(url: url, hidden: hiddenPosts, unfollow: { unfollow(.site(url)) }).padding(.horizontal, shape.margin).id(url)
        case .all:
            everything(days, shape: shape, size: size, leadElsewhere: leadElsewhere)
        }
    }

    // MARK: Everything new

    @ViewBuilder
    private func everything(_ days: [FoundDay], shape: Shape, size: CGSize, leadElsewhere: Bool) -> some View {
        if let newest = days.first {
            let lead = newest.lead
            let rows = newest.finds.filter { $0.id != lead?.id }
            if lead == nil || !(leadElsewhere || shape == .short) { dayTitle(newest.title, margin: shape.margin) }
            if shape == .wide || shape == .short, let lead {
                let count = shape == .short ? 3 : 4
                let beside = Array(rows.prefix(count)), below = Array(rows.dropFirst(count))
                HStack(alignment: .top, spacing: 28) {
                    FoundLead(found: lead, ratio: shape == .short ? 1.9 : 3 / 2).frame(width: shape == .short ? (size.width - 68) * 0.48 : min(540, (size.width - 56) * 0.58))
                    VStack(spacing: 0) { divided(beside) }
                }
                .padding(.horizontal, shape.margin)
                FoundGrid(finds: below, columns: 2).padding(.horizontal, shape.margin).padding(.top, below.isEmpty ? 0 : 20)
            } else {
                // On a wide but low page, such as a Duo beside its sidebar, the photo leaves room for its title.
                let ratio = shape == .medium ? max(3 / 2, (size.width - 56) / max(size.height * 0.5, 1)) : 3 / 2
                if let lead, !leadElsewhere { FoundLead(found: lead, ratio: ratio).padding(.horizontal, shape.margin).padding(.bottom, 8) }
                FoundGrid(finds: rows, columns: shape == .medium && size.width >= 760 || shape == .short ? 2 : 1).padding(.horizontal, shape.margin)
            }
            ForEach(days.dropFirst()) { day in
                dayTitle(day.title, margin: shape.margin).padding(.top, KitchenSpace.section)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: cellColumns(shape)), alignment: .leading, spacing: 20) {
                    ForEach(day.finds) { found in
                        if typeSize.isAccessibilitySize { FoundLead(found: found) } else { FoundCell(found: found) }
                    }
                }
                .padding(.horizontal, shape.margin)
            }
        }
        ending(days, shape: shape, leadElsewhere: leadElsewhere)
    }

    private func cellColumns(_ shape: Shape) -> Int {
        if typeSize.isAccessibilitySize { return 1 }
        return shape == .single || shape.isSplit ? 2 : 3
    }

    private func dayTitle(_ text: String, margin: CGFloat) -> some View {
        Text(text).appFont(.title3, weight: .bold).accessibilityAddTraits(.isHeader)
            .padding(.horizontal, margin).padding(.bottom, KitchenSpace.heading)
    }

    private func divided(_ finds: [FoundRecipe]) -> some View {
        ForEach(finds) { found in
            FoundRow(found: found)
            if found.id != finds.last?.id { Divider() }
        }
    }

    @ViewBuilder
    private func ending(_ days: [FoundDay], shape: Shape, leadElsewhere: Bool) -> some View {
        let feeds = library.feeds
        let posts = loader.items(for: feeds)
        Group {
            if isLoading(days) {
                let layout = shape == .short ? AnyLayout(HStackLayout(alignment: .top, spacing: 28)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                layout {
                    if !leadElsewhere { LeadSkeleton() }
                    FoundRowsSkeleton()
                }
            } else if loader.hasMore(feeds), !posts.isEmpty {
                // With everything here viewed, it looks further back before saying there's nothing new.
                FoundRowsSkeleton(count: 2)
                    .onAppear { Task { await loader.loadMore(feeds) } }
                    .id(posts.count)
            } else if posts.isEmpty, feeds.contains(where: { loader.states[$0.url]?.isFailed == true }) {
                let isOffline = Connection.shared.isOffline
                EmptyStateView(symbol: isOffline ? "wifi.slash" : "exclamationmark.triangle", title: isOffline ? "You're offline" : "Couldn't load new recipes",
                               message: isOffline ? "New recipes show up when you're back." : "None of your sites answered.") {
                    Button("Try Again") { Task { await refresh() } }
                }
            } else {
                VStack(alignment: .leading, spacing: 16) {
                    Text(posts.isEmpty ? "Nothing new yet" : "You're all caught up")
                        .appFont(.title3, weight: .bold)
                        .frame(maxWidth: .infinity)
                    FindSitesRow()
                }
            }
        }
        .padding(.horizontal, shape.margin)
        .padding(.top, days.isEmpty ? 0 : KitchenSpace.section)
    }

    private func isLoading(_ days: [FoundDay]) -> Bool {
        days.isEmpty && loader.items(for: library.feeds).isEmpty && loader.isLoading(library.feeds) && !library.feeds.isEmpty
    }

    // MARK: What's new

    private var hiddenPosts: Set<String> { showViewed ? [] : hidden ?? loader.viewed.ids }

    private var shownDays: [FoundDay] {
        guard selected == .all else { return [] }
        let hidden = hiddenPosts
        return FoundDay.days(loader.finds(for: library.feeds).filter { !hidden.contains($0.id) }, now: referenceDate ?? Date())
    }

    private var newPosts: [String] { loader.items(for: library.feeds).map(\.id).filter { !loader.viewed.contains($0) } }

    private func name(_ name: DiscoverName) -> DiscoverNameItem? {
        switch name {
        case .all: DiscoverNameItem(id: .all, title: "All")
        case .site(let url):
            library.feeds.first { $0.url == url }.map { feed in
                DiscoverNameItem(id: name, title: feed.title, new: (loader.states[url]?.entries ?? []).count { !loader.isViewed($0) })
            }
        case .cookbook(let id): discover.sources.first { $0.id == id }.map { DiscoverNameItem(id: name, title: $0.name) }
        }
    }

    /// Everything you follow, with something new first and by name within that.
    private var sortedNames: [DiscoverName] {
        let sites = library.feeds.compactMap { name(.site($0.url)) }
        let cookbooks = discover.sources.compactMap { name(.cookbook($0.id)) }
        let byName: (DiscoverNameItem, DiscoverNameItem) -> Bool = { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
        return ((sites.filter { $0.new > 0 }.sorted(by: byName)) + (cookbooks + sites.filter { $0.new == 0 }).sorted(by: byName)).map(\.id)
    }

    private var nameItems: [DiscoverNameItem] {
        let current = sortedNames
        let kept = (order ?? current).filter(current.contains)
        return ([.all] + kept + current.filter { !kept.contains($0) }).compactMap(name)
    }

    private func keepSelection() {
        if selected != .all, !sortedNames.contains(selected) { withAnimation(Motion.turn) { selected = .all } }
    }

    private func refresh() async {
        hidden = loader.viewed.ids
        order = nil
        if case .cookbook(let id) = selected { await discover.catalog(for: id)?.load(force: true) }
        await loader.loadAll(library.feeds, force: true)
        order = sortedNames
    }

    // MARK: Menus

    private var more: some View {
        Menu {
            Button("Find Sites", systemImage: "globe") { findingSites = true }
            if !library.feeds.isEmpty {
                Toggle(isOn: $showViewed.animation(Motion.turn)) { Label("Show Viewed Posts", systemImage: "eye") }
                if newPosts.isEmpty {
                    Button("Mark All as New", systemImage: "circle", action: markAllNew).disabled(loader.viewed.count == 0)
                } else {
                    Button("Mark All as Viewed", systemImage: "checkmark.circle", action: markAllViewed)
                }
                if layout == .swipe { Button("Show as List", systemImage: "list.bullet", action: showAsList) }
            }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .accessibilityIdentifier("discover.more")
    }

    private func markAllViewed() {
        let ids = newPosts, before = hidden
        loader.markViewed(ids)
        withAnimation(Motion.turn) { hidden = loader.viewed.ids }
        ToastCenter.shared.show("Marked \(ids.count) \(ids.count == 1 ? "post" : "posts") as viewed") {
            loader.markNew(ids)
            withAnimation(Motion.turn) { hidden = before }
        }
    }

    private func markAllNew() {
        let viewed = loader.viewed.ids, before = hidden
        loader.resetViewed()
        withAnimation(Motion.turn) { hidden = [] }
        ToastCenter.shared.show("Every post is new again") {
            loader.markViewed(viewed)
            withAnimation(Motion.turn) { hidden = before }
        }
    }

    private func showAsList() {
        withAnimation(Motion.turn) { layout = .grouped }
        ToastCenter.shared.show("Showing a list") { layout = .swipe }
    }

    @ViewBuilder
    private func nameMenu(_ name: DiscoverName) -> some View {
        switch name {
        case .all: EmptyView()
        case .site(let url):
            if let site = RecipeSearch.site(ofFeed: url) ?? URL(string: url) { ShareLink(item: site) { Label("Share", systemImage: "square.and.arrow.up") } }
            Button("Unfollow", systemImage: "minus.circle", role: .destructive) { unfollow(name) }
        case .cookbook(let id):
            if let link = discover.sources.first(where: { $0.id == id })?.link { ShareLink(item: link.url) { Label("Share", systemImage: "square.and.arrow.up") } }
            Button("Unfollow", systemImage: "minus.circle", role: .destructive) { unfollow(name) }
        }
    }

    private func unfollow(_ name: DiscoverName) {
        switch name {
        case .all: break
        case .site(let url): if let feed = library.feeds.first(where: { $0.url == url }) { library.unfollow(feed) }
        case .cookbook(let id): if let source = discover.sources.first(where: { $0.id == id }) { discover.unfollow(source) }
        }
    }
}

extension RecipeLibrary {
    func unfollow(_ feed: Feed) {
        Task {
            await remove(feed)
            ToastCenter.shared.show("Unfollowed \(feed.title)", symbol: "minus.circle.fill") { await self.add(feed) }
        }
    }
}

extension DiscoverController {
    func unfollow(_ source: DiscoverSource) {
        let index = sources.firstIndex { $0.id == source.id }
        remove(source)
        ToastCenter.shared.show("Unfollowed \(source.name)", symbol: "minus.circle.fill") { self.restore(source, at: index) }
    }
}

extension FeedLoader {
    func finds(for feeds: [Feed]) -> [FoundRecipe] {
        let byEntry = Dictionary(feeds.flatMap { feed in (states[feed.url]?.entries ?? []).map { ($0.id, feed) } }, uniquingKeysWith: { first, _ in first })
        return items(for: feeds).map { FoundRecipe(entry: $0.entry, feed: byEntry[$0.id]) }
    }
}

/// The way to more sites, at the end of the page.
struct FindSitesRow: View {
    var body: some View {
        NavigationLink { FindSitesPage() } label: {
            LinkTile(symbol: "globe", title: "Find Sites", detail: "Blogs, channels and friends' cookbooks")
        }
        .buttonStyle(.plain)
        .slidesIn(once: "findSites")
    }
}

/// Found recipes in rows, side by side where there's room.
struct FoundGrid: View {
    let finds: [FoundRecipe]
    var columns = 1
    var showsCredit = true

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 28, alignment: .top), count: columns), alignment: .leading, spacing: 0) {
            ForEach(finds) { found in
                VStack(spacing: 0) {
                    FoundRow(found: found, showsCredit: showsCredit)
                    if found.id != finds.last?.id || columns > 1 { Divider() }
                }
            }
        }
    }
}

struct LeadSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            RoundedRectangle(cornerRadius: Radius.large, style: .continuous).fill(.well).aspectRatio(3 / 2, contentMode: .fit)
            Capsule().fill(.well).frame(width: 130, height: 12)
            Capsule().fill(.well).frame(height: 22)
        }
        .loadingPlaceholder()
        .allowsHitTesting(false)
    }
}

// MARK: - One place

/// One site's posts, or one cookbook's recipes: how many and where, then rows with no maker's name on them.
private struct PlaceHeader<Trailing: View>: View {
    let title: String
    let host: String
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).appFont(.headline)
                if !host.isEmpty { Text(host).appFont(.subheadline).foregroundStyle(.secondary).lineLimit(1) }
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 12)
            trailing
        }
        .padding(.bottom, 8)
    }
}

private let placeColumns = [GridItem(.adaptive(minimum: 320), spacing: 28, alignment: .top)]

struct SiteRecipes: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    let url: String
    var title: String?
    var hidden: Set<String> = []
    var unfollow: (() -> Void)?

    private var feed: Feed? { library.feeds.first { $0.url == url } }
    private var name: String { feed?.title ?? title ?? host }
    private var host: String { FoundCredit.host(of: URL(string: url)).replacingOccurrences(of: "feeds.feedburner.com", with: "") }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch loader.states[url] {
            case .loaded(let entries):
                let shown = entries.filter { !hidden.contains($0.id) }
                let new = entries.count { !loader.isViewed($0) }
                PlaceHeader(title: new > 0 ? "\(new) new" : "You're all caught up", host: host) { EmptyView() }
                LazyVGrid(columns: placeColumns, alignment: .leading, spacing: 0) {
                    ForEach(shown) { entry in
                        VStack(spacing: 0) {
                            FoundRow(found: FoundRecipe(entry: entry, feed: feed ?? Feed(url: url, title: name)), showsCredit: false)
                            Divider()
                        }
                    }
                }
                if !loader.exhausted.contains(url) {
                    FoundRowsSkeleton(count: 2).onAppear { Task { await loader.loadMore(url: url) } }.id(entries.count)
                }
            case .failed:
                EmptyStateView(symbol: "exclamationmark.triangle", title: "Couldn't load \(name)", message: "It may be down, or it may have moved.") {
                    HStack {
                        Button("Try Again") { Task { await loader.load(url: url, force: true) } }
                        if let unfollow { Button("Unfollow", role: .destructive, action: unfollow) }
                    }
                }
            case .loading, nil:
                FoundRowsSkeleton(count: 5)
            }
        }
        .task(id: url) { await loader.load(url: url) }
    }
}

struct CookbookRecipes: View {
    @ObservedObject var catalog: DiscoverCatalog
    @Binding var category: RecipeCollection
    var unfollow: (() -> Void)?

    private var recipes: [Recipe] {
        let found = category.filter(catalog.library.recipes)
        return category == .recent ? found : found.sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            switch catalog.state {
            case .loading:
                FoundRowsSkeleton(count: 5)
            case .failed where catalog.isDenied:
                EmptyStateView(symbol: "key.slash", title: "This link no longer works", message: "Ask for a new one. Recipes you saved from \(catalog.source.name) stay.") {
                    if let unfollow { Button("Unfollow", role: .destructive, action: unfollow) }
                }
            case .failed:
                EmptyStateView(symbol: "exclamationmark.triangle", title: "Couldn't load \(catalog.source.name)", message: "It may be down, or you may be offline.") {
                    HStack {
                        Button("Try Again") { Task { await catalog.load(force: true) } }
                        if let unfollow { Button("Unfollow", role: .destructive, action: unfollow) }
                    }
                }
            case .loaded where catalog.library.recipes.isEmpty:
                EmptyStateView(symbol: "book", title: "No recipes yet", message: "\(catalog.source.name) has nothing to look through yet.")
            case .loaded:
                let shown = recipes
                PlaceHeader(title: shown.count == 1 ? "1 recipe" : "\(shown.count.formatted()) recipes", host: catalog.source.host) { categories }
                LazyVGrid(columns: placeColumns, alignment: .leading, spacing: 0) {
                    ForEach(shown) { recipe in
                        VStack(spacing: 0) {
                            FoundRow(found: FoundRecipe(recipe: recipe, in: catalog.source), showsCredit: false)
                            Divider()
                        }
                    }
                }
            }
        }
        .task { await catalog.load() }
    }

    private var categories: some View {
        Menu {
            Picker("Category", selection: $category.animation(Motion.turn)) {
                Text("All Categories").tag(RecipeCollection.all)
                Text("Newest").tag(RecipeCollection.recent)
                if !RecipeCollection.uncategorized.filter(catalog.library.recipes).isEmpty { Text("Uncategorized").tag(RecipeCollection.uncategorized) }
            }
            .pickerStyle(.inline)
            if !catalog.library.categoryTree.isEmpty { items(catalog.library.categoryTree) }
        } label: {
            HStack(spacing: 4) {
                Text(category == .all ? "All Categories" : category == .recent ? "Newest" : category.title).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
            .appFont(.subheadline, weight: .semibold)
            .foregroundStyle(.tint)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
    }

    private func items(_ nodes: [CategoryNode]) -> AnyView {
        AnyView(ForEach(nodes) { node in
            if node.children.isEmpty {
                choice(node.name, .category(node.path))
            } else {
                Menu(node.name) {
                    choice("All \(node.name)", .category(node.path))
                    items(node.children)
                }
            }
        })
    }

    private func choice(_ title: String, _ collection: RecipeCollection) -> some View {
        Toggle(title, isOn: Binding { category == collection } set: { _ in withAnimation(Motion.turn) { category = collection } })
    }
}

// MARK: - One at a time

/// A post to a screen, for people who chose to read this way.
private struct OneAtATime: View {
    private static let endID = "caught-up"

    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @AppStorage(AppSettings.Key.feedMarkViewed) private var markMode = FeedMarkMode.onClose
    let hidden: Set<String>
    let refresh: () async -> Void
    @State private var position: String?

    var body: some View {
        let finds = loader.finds(for: library.feeds).filter { !hidden.contains($0.id) }
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(finds) { found in
                    FoundPoster(found: found)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .onAppear {
                            guard finds.suffix(3).contains(where: { $0.id == found.id }), loader.hasMore(library.feeds) else { return }
                            Task { await loader.loadMore(library.feeds) }
                        }
                }
                if finds.isEmpty, loader.isLoading(library.feeds) || loader.hasMore(library.feeds) {
                    LeadSkeleton().padding(20)
                        .containerRelativeFrame([.horizontal, .vertical])
                        .task(id: loader.items(for: library.feeds).count) { await loader.loadMore(library.feeds) }
                } else if !loader.hasMore(library.feeds) {
                    VStack(spacing: 16) {
                        Text("You're all caught up").appFont(.title3, weight: .bold)
                        FindSitesRow()
                    }
                    .padding(20)
                    .containerRelativeFrame([.horizontal, .vertical])
                    .id(Self.endID)
                }
            }
            .scrollTargetLayout()
        }
        .scrollPosition(id: $position)
        .scrollTargetBehavior(.paging)
        .scrollIndicators(.hidden)
        .fruitRefreshable { await refresh() }
        .onChange(of: position) { old, new in
            // The position starts unset on the first page.
            guard markMode != .manual, let old = old ?? finds.first?.id, old != Self.endID, let new,
                  let from = finds.firstIndex(where: { $0.id == old }) else { return }
            let to = finds.firstIndex(where: { $0.id == new }) ?? finds.count
            if to > from { loader.markViewed([old]) }
        }
    }
}
