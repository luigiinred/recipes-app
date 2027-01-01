import RecipeKit
import SwiftUI

/// Recipes that aren't yours for a search: what you follow first, then the web and videos in one batch at the end.
@MainActor @Observable
final class FoundSearch {
    enum Service: String, CaseIterable {
        case cookbooks, sites, web, youTube

        var name: String {
            switch self {
            case .cookbooks: "your friends' cookbooks"
            case .sites: "the sites you follow"
            case .web: "the web"
            case .youTube: "YouTube"
            }
        }
    }

    typealias Answer = @Sendable () async throws -> [FoundRecipe]

    /// How long quick answers wait for slow ones.
    nonisolated static let patience: Duration = .seconds(3)
    nonisolated static let pauseInTyping: Duration = .milliseconds(500)

    private(set) var list = FoundList<FoundRecipe>()
    private(set) var isSearching = false
    private(set) var failed: [Service] = []
    private(set) var isOffline = false
    private var query = ""
    /// The last query searched to the end, so coming back from a result doesn't search it again.
    private var finished: String?
    @ObservationIgnored let isSeeded: Bool

    init() { isSeeded = false }

    /// Fixed results for previews and snapshots, which never search.
    init(seed: [FoundRecipe], isSearching: Bool = false, failed: [Service] = [], isOffline: Bool = false) {
        isSeeded = true
        list.append(seed, key: Self.key)
        self.isSearching = isSearching
        self.failed = failed
        self.isOffline = isOffline
    }

    var results: [FoundRecipe] { list.items }
    /// Every place answered and there was nothing.
    var foundNothing: Bool { !isSearching && failed.isEmpty && !isOffline && results.isEmpty }
    var failureLine: String? {
        guard !isOffline, !failed.isEmpty else { return nil }
        return "Couldn't reach \(failed.map(\.name).formatted(.list(type: .and)))."
    }

    /// Call from a `.task(id:)`, so a newer query cancels this one. `isMine` keeps a recipe out of New to You while it's listed above.
    func run(_ text: String, local: [FoundRecipe], services: [(Service, Answer)], isMine: (FoundRecipe) -> Bool,
             offline: Bool = false, pause: Duration = pauseInTyping, patience: Duration = patience) async {
        guard !isSeeded, text != finished else { return }
        query = text
        finished = nil
        failed = []
        isOffline = false
        list = FoundList()
        isSearching = !text.isEmpty && !services.isEmpty
        guard !text.isEmpty else { return }
        list.append(local.filter { !isMine($0) }, key: Self.key)
        try? await Task.sleep(for: pause)
        guard !Task.isCancelled else { return }
        if offline {
            isOffline = true
            isSearching = false
            return
        }

        var batch = AnswerBatch<Service, FoundRecipe>(services.map(\.0))
        await withTaskGroup(of: (Service, Result<[FoundRecipe], Error>)?.self) { group in
            for (service, answer) in services {
                group.addTask {
                    do { return (service, .success(try await answer())) } catch { return (service, .failure(error)) }
                }
            }
            group.addTask {
                try? await Task.sleep(for: patience)
                return nil
            }
            for await event in group {
                guard !Task.isCancelled else { break }
                let late: [FoundRecipe]
                switch event {
                case nil: late = batch.release()
                case (let service, .success(let found))?: late = batch.answer(service, with: found)
                case (let service, .failure(let error))?:
                    late = batch.answer(service, with: [])
                    if error.isOffline { isOffline = true } else { failed.append(service) }
                }
                list.append(late.filter { !isMine($0) }, key: Self.key)
                if !batch.isWaiting { break }
            }
            group.cancelAll()
        }
        guard !Task.isCancelled else { return }
        // One place out of reach while others answered is that place's trouble, not the connection's.
        if isOffline, !results.isEmpty, results.count > local.count { isOffline = false }
        isSearching = false
        if failed.isEmpty, !isOffline { finished = text }
    }

    func retry() { finished = nil }

    private static func key(_ found: FoundRecipe) -> String? { found.keys.first ?? found.id }
}

/// The app's one search: yours first, then what's new to you.
struct RecipeSearchList<MineMenu: View>: View {
    static var mineShown: Int { 3 }

    private let finds = Finds()
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @EnvironmentObject private var discover: DiscoverController
    @Environment(\.appAccent) private var accent
    @Environment(\.appearance) private var appearance
    let query: String
    let mine: [Recipe]
    var margin: CGFloat
    /// The Recipes page lists every match; anywhere else starts with a few.
    var showsAllMine: Bool
    /// Off on a tag's page, which only looks through your recipes.
    var looksFurther: Bool
    let open: (Recipe.ID) -> Void
    @ViewBuilder let menu: (Recipe) -> MineMenu
    @State private var search: FoundSearch
    @State private var expanded = false
    @State private var attempt = 0

    init(query: String, mine: [Recipe], margin: CGFloat = 20, showsAllMine: Bool = false, looksFurther: Bool = true, search: FoundSearch? = nil,
         open: @escaping (Recipe.ID) -> Void, @ViewBuilder menu: @escaping (Recipe) -> MineMenu) {
        self.query = query
        self.mine = mine
        self.margin = margin
        self.showsAllMine = showsAllMine
        self.looksFurther = looksFurther
        self.open = open
        self.menu = menu
        _search = State(initialValue: search ?? FoundSearch())
    }

    private var text: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var pasted: URL? { looksFurther ? RecipeAddress.pasted(text) : nil }
    private var columns: [GridItem] { [GridItem(.adaptive(minimum: 320), spacing: 24, alignment: .top)] }

    private struct Ask: Hashable {
        let text: String
        let attempt: Int
    }

    var body: some View {
        VStack(alignment: .leading, spacing: KitchenSpace.section) {
            if search.isOffline { offline }
            if let pasted {
                FoundRow(found: FoundRecipe(link: pasted, title: "Open this recipe"), swipes: false)
            } else {
                if !mine.isEmpty { mineSection }
                if looksFurther { newSection }
            }
        }
        .padding(.horizontal, margin)
        .task(id: Ask(text: pasted == nil && looksFurther ? text : "", attempt: attempt)) {
            let text = pasted == nil && looksFurther ? text : ""
            await search.run(text, local: local(text), services: services(text), isMine: { [finds] in finds.recipe(for: $0)?.matches(text) == true },
                             offline: Connection.shared.isOffline)
        }
        .onChange(of: text) { expanded = false }
    }

    private var mineSection: some View {
        let shown = showsAllMine || expanded ? mine : Array(mine.prefix(Self.mineShown))
        return VStack(alignment: .leading, spacing: KitchenSpace.heading - 8) {
            SectionHeader(title: "In My Recipes", accessory: shown.count < mine.count
                ? .init(title: "All \(mine.count)", symbol: "chevron.down") { withAnimation(Motion.turn) { expanded = true } } : nil)
            LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
                ForEach(shown) { recipe in
                    // A tap, not a Button: a Mac button holds the mouse and the row never starts dragging.
                    RecipeRow(recipe: recipe)
                        .contentShape(Rectangle())
                        .onTapGesture { open(recipe.id) }
                        .accessibilityElement(children: .combine)
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { open(recipe.id) }
                        .accessibilityIdentifier("search.recipe.\(recipe.title)")
                        .draggable(RecipeDragItem(id: recipe.id)) {
                            RecipeRow(recipe: recipe).padding(8).dragPreviewEnvironment(library, accent: accent, appearance: appearance)
                        }
                        .contextMenu { menu(recipe) }
                }
            }
        }
    }

    @ViewBuilder
    private var newSection: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !search.results.isEmpty || search.isSearching {
                SectionHeader(title: "New to You")
                LazyVGrid(columns: columns, alignment: .leading, spacing: 0) {
                    ForEach(search.results) { FoundRow(found: $0, swipes: false) }
                }
                if search.isSearching { FoundRowsSkeleton() }
            } else if search.foundNothing, mine.isEmpty {
                Text("No recipes found").appFont(.title3, weight: .bold)
                Text("Check the spelling, or try fewer words.").appFont(.subheadline).foregroundStyle(.secondary)
            }
            if let line = search.failureLine {
                HStack {
                    Text(line).appFont(.subheadline).foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    Button("Try Again", action: retry).appFont(.subheadline, weight: .semibold).foregroundStyle(.tint).buttonStyle(.borderless)
                }
                .frame(minHeight: 44)
            }
            if !search.isOffline { SearchTheWebLink(query: text).padding(.top, 12) }
        }
    }

    private var offline: some View {
        HStack(spacing: 12) {
            Image(systemName: "wifi.slash")
            Text("**You're offline.** This is what's saved on your \(DeviceName.current).").appFont(.subheadline)
            Spacer(minLength: 0)
            Button("Try Again", action: retry).appFont(.subheadline, weight: .semibold).foregroundStyle(.tint).buttonStyle(.borderless)
        }
        .padding(16)
        .background(.well, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
    }

    private func retry() {
        search.retry()
        attempt += 1
    }

    /// What can be answered without waiting: posts and cookbooks already on the device.
    private func local(_ text: String) -> [FoundRecipe] {
        guard !text.isEmpty else { return [] }
        let posts = library.feeds.flatMap { feed in
            (loader.states[feed.url]?.entries ?? []).filter { Recipe(title: $0.title).matches(text) }.map { FoundRecipe(entry: $0, feed: feed) }
        }
        return Array(posts.prefix(12)) + loadedCookbooks.flatMap { Self.matches(text, in: $0) }
    }

    private var catalogs: [DiscoverCatalog] { discover.sources.compactMap { discover.catalog(for: $0.id) } }
    private var loadedCookbooks: [DiscoverCatalog] { catalogs.filter { $0.state == .loaded } }

    private static func matches(_ text: String, in catalog: DiscoverCatalog) -> [FoundRecipe] {
        catalog.library.recipes.filter { $0.matches(text) }.prefix(8).map { FoundRecipe(recipe: $0, in: catalog.source) }
    }

    private func services(_ text: String) -> [(FoundSearch.Service, FoundSearch.Answer)] {
        var services: [(FoundSearch.Service, FoundSearch.Answer)] = []
        let waiting = catalogs.filter { $0.state != .loaded }
        if !waiting.isEmpty {
            services.append((.cookbooks, { @MainActor in
                for catalog in waiting { await catalog.load() }
                return waiting.flatMap { Self.matches(text, in: $0) }
            }))
        }
        if SearchSetting.searchFollowedSites.isOn {
            let feeds = library.feeds
            var names: [URL: String] = [:]
            for feed in feeds { if let site = RecipeSearch.site(ofFeed: feed.url), names[site] == nil { names[site] = feed.title } }
            let sites = Array(names.prefix(12))
            if !sites.isEmpty { services.append((.sites, { try await Self.search(sites, for: text) })) }
        }
        if SearchSetting.searchWeb.isOn { services.append((.web, { try await GoogleResults.search(text).map(FoundRecipe.init(result:)) })) }
        if SearchSetting.searchYouTube.isOn { services.append((.youTube, { try await RecipeSearch.youTube(text).map(FoundRecipe.init(result:)) })) }
        return services
    }

    /// Some sites answering is an answer; only all of them failing is a failure.
    private nonisolated static func search(_ sites: [(key: URL, value: String)], for text: String) async throws -> [FoundRecipe] {
        try await withThrowingTaskGroup(of: Result<[FoundRecipe], Error>.self) { group in
            for site in sites {
                group.addTask {
                    do {
                        return .success(try await RecipeSearch.wordPress(site: site.key, query: text).map { result in
                            var found = FoundRecipe(result: result)
                            found.credit.name = site.value
                            return found
                        })
                    } catch { return .failure(error) }
                }
            }
            var all: [FoundRecipe] = [], problem: Error?, answered = false
            for try await result in group {
                switch result {
                case .success(let found): all += found; answered = true
                case .failure(let error): problem = error
                }
            }
            if !answered, let problem { throw problem }
            return all
        }
    }
}

extension RecipeSearchList where MineMenu == EmptyView {
    init(query: String, mine: [Recipe], margin: CGFloat = 20, search: FoundSearch? = nil, open: @escaping (Recipe.ID) -> Void) {
        self.init(query: query, mine: mine, margin: margin, search: search, open: open) { _ in EmptyView() }
    }
}

@MainActor
enum DeviceName {
    static var current: String {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
        #else
        "Mac"
        #endif
    }
}

/// The search on its own page or in a Mac window's trailing column.
struct RecipeSearchResults: View {
    @EnvironmentObject private var library: RecipeLibrary
    let query: String
    /// Opens one of your recipes; without it a recipe pushes onto the surrounding stack.
    var openRecipe: ((UUID) -> Void)?
    var search: FoundSearch?
    @State private var opened: Recipe?

    private var mine: [Recipe] {
        library.recipes.filter { $0.matches(query.trimmingCharacters(in: .whitespacesAndNewlines)) }
            .sorted { $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending }
    }

    var body: some View {
        ScrollView {
            RecipeSearchList(query: query, mine: mine, search: search) { id in
                if let openRecipe { openRecipe(id) } else { opened = library.recipe(id: id) }
            }
            .padding(.vertical, 16)
        }
        .themedCanvas()
        .navigationDestination(item: $opened) { RecipeDetailView(recipe: $0).id($0.id) }
    }
}
