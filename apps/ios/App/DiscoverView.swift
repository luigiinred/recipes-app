import RecipeKit
import SwiftUI

/// Set inside Discover, where the Recipes tab's views show a shared server's recipes read-only and offer to add them to yours.
struct DiscoverScope {
    let catalog: DiscoverCatalog
    let mine: RecipeLibrary

    func found(_ recipe: Recipe) -> FoundRecipe { FoundRecipe(recipe: recipe, in: catalog.source) }
}

private struct DiscoverScopeKey: EnvironmentKey {
    static let defaultValue: DiscoverScope? = nil
}

extension EnvironmentValues {
    var discover: DiscoverScope? {
        get { self[DiscoverScopeKey.self] }
        set { self[DiscoverScopeKey.self] = newValue }
    }
}

enum DiscoverRoute: Hashable {
    case home
    case collection(RecipeCollection)
    case recipe(UUID)
}

/// A page inside one Discover server: its home, a collection or category, or a recipe.
struct DiscoverPage: View {
    @EnvironmentObject private var discover: DiscoverController
    let sourceID: UUID
    let route: DiscoverRoute
    let open: (Recipe.ID) -> Void

    var body: some View {
        if let catalog = discover.catalog(for: sourceID) {
            DiscoverCatalogPage(catalog: catalog, route: route, open: open)
        } else {
            EmptyStateView(symbol: "binoculars", title: "Server removed", message: "This server isn't in Discover anymore.").themedCanvas()
        }
    }
}

private struct DiscoverCatalogPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @ObservedObject var catalog: DiscoverCatalog
    let route: DiscoverRoute
    let open: (Recipe.ID) -> Void
    @State private var selection: Recipe.ID?

    var body: some View {
        content
            .environmentObject(catalog.library)
            .environment(\.discover, DiscoverScope(catalog: catalog, mine: library))
            .task { await catalog.load() }
            .onChange(of: selection) { _, id in
                guard let id else { return }
                open(id)
                selection = nil
            }
    }

    @ViewBuilder
    private var content: some View {
        switch route {
        case .home:
            DiscoverHomeView(catalog: catalog)
        case .collection(let collection):
            RecipeListView(collection: .constant(collection), selection: $selection)
        case .recipe(let id):
            if let recipe = catalog.library.recipe(id: id) {
                FoundRecipePage(found: FoundRecipe(recipe: recipe, in: catalog.source)).environmentObject(library)
            } else {
                DiscoverStatusView(catalog: catalog)
            }
        }
    }
}

/// What a Discover server's home shows before its recipes arrive, or when it has none.
struct DiscoverStatusView: View {
    @ObservedObject var catalog: DiscoverCatalog

    var body: some View {
        switch catalog.state {
        case .loading:
            RecipeRowsSkeleton().padding(.top, 16)
        case .failed(let message):
            EmptyStateView(symbol: "exclamationmark.triangle", title: "Couldn't reach \(catalog.source.name)", message: message) {
                Button("Try Again") { Task { await catalog.load() } }
            }
        case .loaded:
            EmptyStateView(symbol: "binoculars", title: "No recipes", message: "\(catalog.source.name) has no recipes to browse yet.")
        }
    }
}

/// Discover when more than one server has been shared: pick which one to browse.
struct DiscoverSourcesView: View {
    @EnvironmentObject private var discover: DiscoverController

    var body: some View {
        List(discover.sources) { source in
            NavigationLink(value: RecipesRoute.discover(source.id, .home)) {
                Label {
                    Text(source.name)
                    if let username = source.username, !username.isEmpty { Text(username) }
                } icon: {
                    Image(systemName: "server.rack")
                }
            }
            .themedRow(raised: true)
        }
        .themedCanvas()
        .navigationTitle("Discover")
    }
}

/// Home's way into Discover: straight into the server when only one has been shared.
struct DiscoverEntryTile: View {
    @Environment(\.openRecipesRoute) private var openRoute
    let sources: [DiscoverSource]

    private var detail: String {
        sources.count == 1 ? sources[0].name : "\(sources.count) servers"
    }

    var body: some View {
        Button { openRoute(.discoverHome(sources)) } label: {
            LinkTile(symbol: "binoculars", title: "Browse Shared Recipes", detail: detail)
        }
        .buttonStyle(.borderless)
        .foregroundStyle(.primary)
    }
}

/// A Discover server's home: its collections, then its categories to drill into.
private struct DiscoverHomeView: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.discover) private var scope
    @Environment(\.horizontalSizeClass) private var sizeClass
    @ObservedObject var catalog: DiscoverCatalog

    private var collections: [RecipeCollection] {
        [.all, .recent, .uncategorized].filter { $0 != .uncategorized || !$0.filter(library.recipes).isEmpty }
    }

    var body: some View {
        Group {
            if library.recipes.isEmpty {
                DiscoverStatusView(catalog: catalog)
            } else if sizeClass == .regular {
                grid
            } else {
                list
            }
        }
        .themedCanvas()
        .navigationTitle(catalog.source.name)
    }

    private var list: some View {
        List {
            Section {
                ForEach(collections, id: \.self) { collection in
                    NavigationLink(value: RecipesRoute.opening(collection, in: scope)) {
                        LabeledContent {
                            Text("\(collection.filter(library.recipes).count)").foregroundStyle(.secondary).monospacedDigit()
                        } label: {
                            Label(collection.title, systemImage: collection.symbol)
                        }
                    }
                    .themedRow(raised: true)
                }
            }
            if !library.categoryTree.isEmpty {
                Section("Categories") {
                    ForEach(library.categoryTree) { CategoryRow(node: $0) }
                }
            }
        }
        .contentMargins(.top, 16, for: .scrollContent)
        .refreshable { await catalog.load(force: true) }
    }

    private var grid: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                GridSection(title: nil, minimum: 240, spacing: 16) {
                    ForEach(collections, id: \.self) { FolderTile(collection: $0, recipes: library.recipes, scope: scope) }
                }
                if !library.categoryTree.isEmpty {
                    GridSection(title: "Categories", minimum: 240, spacing: 16) {
                        ForEach(library.categoryTree) {
                            FolderTile(collection: .category($0.path), symbol: $0.children.isEmpty ? "tag" : "folder", recipes: library.recipes, scope: scope)
                        }
                    }
                }
            }
            .padding(24)
        }
        .refreshable { await catalog.load(force: true) }
    }
}

/// The Mealie servers you browse, on the Discover tab: each opens read-only, nested in the tab.
struct MealieServersShelf: View {
    @EnvironmentObject private var discover: DiscoverController
    @State private var adding = false

    /// Only servers already added show; Mealie stays out of Discover for anyone not using it.
    var body: some View {
        Group {
            if !discover.sources.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionHeader(title: "Mealie Servers", accessory: .init(title: "Add Server", symbol: "plus") { adding = true })
                    ForEach(discover.sources) { source in
                        NavigationLink(value: RecipesRoute.discover(source.id, .home)) { MealieServerTile(source: source) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                if let link = source.link {
                                    Button("Copy Read-Only Link", systemImage: "link") { Pasteboard.copy(link.url.absoluteString) }
                                }
                                Button("Remove", systemImage: "trash", role: .destructive) { discover.remove(source) }
                            }
                    }
                }
                .padding(.horizontal)
            }
        }
        .panel(isPresented: $adding) { AddDiscoverSheet() }
    }
}

struct MealieServerTile: View {
    let title: String
    let detail: String
    let symbol: String

    init(title: String, detail: String, symbol: String) {
        self.title = title
        self.detail = detail
        self.symbol = symbol
    }

    init(source: DiscoverSource) {
        title = source.name
        detail = [source.label == nil ? nil : source.host, source.username?.isEmpty == false ? source.username : nil,
                  source.group.map { "public group \($0)" }]
            .compactMap { $0 }.joined(separator: " · ")
        symbol = "binoculars"
    }

    var body: some View {
        LinkTile(symbol: symbol, title: title, detail: detail)
    }
}

extension RecipesRoute {
    /// Discover on the Recipes home: straight into the server when there's only one.
    static func discoverHome(_ sources: [DiscoverSource]) -> RecipesRoute {
        if sources.count == 1, let only = sources.first { return .discover(only.id, .home) }
        return .discoverSources
    }

    /// Opens a collection or category in the library that's showing, which inside Discover is the server's.
    static func opening(_ collection: RecipeCollection, in scope: DiscoverScope?) -> RecipesRoute {
        guard let scope else { return .collection(collection) }
        return .discover(scope.catalog.source.id, .collection(collection))
    }
}
