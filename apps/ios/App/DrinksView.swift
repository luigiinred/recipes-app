import ImageIO
import RecipeKit
import SwiftUI

extension CocktailDB {
    /// Reads the copy bundled in the app; debug builds prefer the one in `.local`.
    static var forApp: CocktailDB {
        #if DEBUG
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent(".local/cocktaildb.json")
        if let saved = CocktailDB.saved(at: file) { return saved }
        #endif
        if let folder = Bundle.main.url(forResource: "DrinksData", withExtension: nil),
           let bundled = CocktailDB.saved(at: folder.appendingPathComponent("cocktaildb.json"), photos: folder.appendingPathComponent("photos")) {
            return bundled
        }
        return .live
    }
}

struct DrinkShelf: Identifiable, Hashable {
    let choice: CocktailBrowseChoice
    var drinks: [CocktailSummary]
    var id: String { choice.id }
}

@MainActor
final class DrinksController: ObservableObject {
    enum State: Equatable {
        case loading
        case loaded([CocktailSummary])
        case failed(String)
    }

    enum Shelves: Equatable {
        case loading
        case loaded([DrinkShelf])
        case failed(String)
    }

    @Published private(set) var state = State.loading
    @Published private(set) var shelves = Shelves.loading
    private var details: [String: Cocktail] = [:]
    private let db: CocktailDB
    /// A fixed state for previews and snapshots, which never goes to the network.
    let isSeeded: Bool

    init(db: CocktailDB = .forApp, seed: State? = nil, shelves: Shelves? = nil, details: [Cocktail] = []) {
        self.db = db
        isSeeded = seed != nil || shelves != nil
        state = seed ?? .loading
        self.shelves = shelves ?? .loading
        for cocktail in details { self.details[cocktail.id] = cocktail }
    }

    func loadShelves() async {
        if case .loaded = shelves { return }
        shelves = .loading
        let db = db
        let found = await withTaskGroup(of: DrinkShelf?.self) { group in
            for choice in CocktailBrowseChoice.spirits {
                group.addTask { (try? await db.browse(choice)).map { DrinkShelf(choice: choice, drinks: $0) } }
            }
            var all: [DrinkShelf] = []
            for await shelf in group { if let shelf { all.append(shelf) } }
            return all
        }
        guard !Task.isCancelled else { return }
        let order = CocktailBrowseChoice.spirits.map(\.id)
        let shown = found.filter { !$0.drinks.isEmpty }.sorted { order.firstIndex(of: $0.id)! < order.firstIndex(of: $1.id)! }
        shelves = shown.isEmpty ? .failed(CocktailDB.Failure.unreachable.localizedDescription) : .loaded(shown)
    }

    /// Drinks with something from every ingredient choice, and from any of the spirits when some are picked.
    func filter(spirits: [CocktailBrowseChoice], ingredients: [CocktailBrowseChoice], text: String) async {
        state = .loading
        do {
            var found = try await db.browse(all: ingredients)
            if !spirits.isEmpty {
                var ids = Set<String>()
                for spirit in spirits { ids.formUnion(try await db.browse(spirit).map(\.id)) }
                found = found.filter { ids.contains($0.id) }
            }
            if !text.isEmpty { found = found.filter { $0.name.localizedCaseInsensitiveContains(text) } }
            if !Task.isCancelled { state = .loaded(found) }
        } catch {
            if !Task.isCancelled { state = .failed(error.localizedDescription) }
        }
    }

    func search(_ text: String) async {
        state = .loading
        do {
            let found = try await db.search(text)
            for cocktail in found { details[cocktail.id] = cocktail }
            if !Task.isCancelled { state = .loaded(found.map(CocktailSummary.init)) }
        } catch {
            if !Task.isCancelled { state = .failed(error.localizedDescription) }
        }
    }

    func cached(_ id: String) -> Cocktail? { details[id] }

    func matching(_ text: String) async -> [CocktailSummary] { (try? await db.drinks(matching: text)) ?? [] }

    func cocktail(_ id: String) async throws -> Cocktail? {
        if let cached = details[id] { return cached }
        let found = try await db.lookup(id)
        details[id] = found
        return found
    }
}

@MainActor
struct DrinksView: View {
    @StateObject private var drinks: DrinksController
    @State private var spirits: [CocktailBrowseChoice]
    @State private var ingredients: [CocktailBrowseChoice]
    @State private var query = ""
    #if os(macOS)
    @FocusState private var fieldFocused: Bool
    #endif

    init(controller: DrinksController? = nil, spirits: [CocktailBrowseChoice] = [], ingredients: [CocktailBrowseChoice] = []) {
        _drinks = StateObject(wrappedValue: controller ?? DrinksController())
        _spirits = State(initialValue: spirits)
        _ingredients = State(initialValue: ingredients)
    }

    private var text: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private struct Lookup: Hashable {
        let spirits: [CocktailBrowseChoice]
        let ingredients: [CocktailBrowseChoice]
        let text: String
    }

    @ViewBuilder
    private var content: some View {
        #if os(macOS)
        DrinksContent(drinks: drinks, spirits: $spirits, ingredients: $ingredients, query: $query, fieldFocused: fieldFocused)
        #else
        DrinksContent(drinks: drinks, spirits: $spirits, ingredients: $ingredients, query: $query, fieldFocused: false)
        #endif
    }

    var body: some View {
        content
            .themedCanvas()
        .navigationTitle("Drinks")
        #if os(macOS)
        .drinksSearch($query, focused: $fieldFocused)
        #else
        .drinksSearch($query)
        #endif
        .task(id: Lookup(spirits: spirits, ingredients: ingredients, text: text)) {
            guard !drinks.isSeeded else { return }
            if !ingredients.isEmpty {
                if !text.isEmpty { try? await Task.sleep(for: .milliseconds(350)) }
                if !Task.isCancelled { await drinks.filter(spirits: spirits, ingredients: ingredients, text: text) }
            } else if !text.isEmpty {
                try? await Task.sleep(for: .milliseconds(350))
                if !Task.isCancelled { await drinks.search(text) }
            } else {
                await drinks.loadShelves()
            }
        }
        #if os(iOS)
        .toolbar {
            ToolbarSpacer(.flexible, placement: .bottomBar)
            DefaultToolbarItem(kind: .search, placement: .bottomBar)
        }
        #endif
    }
}

private struct DrinksContent: View {
    @ObservedObject var drinks: DrinksController
    @Binding var spirits: [CocktailBrowseChoice]
    @Binding var ingredients: [CocktailBrowseChoice]
    @Binding var query: String
    let fieldFocused: Bool
    @Environment(\.isSearching) private var isSearching
    @EnvironmentObject private var library: RecipeLibrary

    private let margin: CGFloat = 16

    private var text: String { query.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var inResults: Bool { !ingredients.isEmpty || !text.isEmpty }
    private var searching: Bool { isSearching || fieldFocused || inResults }
    private var anyFilter: Bool { !spirits.isEmpty || !ingredients.isEmpty }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if inResults { results } else { shelves }
            }
            .padding(.vertical)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if searching { filterBar }
        }
    }

    private func toggle(_ choice: CocktailBrowseChoice, in list: Binding<[CocktailBrowseChoice]>) {
        withAnimation(.snappy) {
            if let index = list.wrappedValue.firstIndex(of: choice) {
                list.wrappedValue.remove(at: index)
            } else {
                list.wrappedValue.append(choice)
            }
        }
    }

    private var filterBar: some View {
        let offered = CocktailBrowseChoice.pantry.filter { !ingredients.contains($0) }
        let typedIsNew = !text.isEmpty && !CocktailBrowseChoice.pantry.contains { $0.title.caseInsensitiveCompare(text) == .orderedSame }
            && !ingredients.contains { $0.title.caseInsensitiveCompare(text) == .orderedSame }
        return VStack(alignment: .leading, spacing: 8) {
            chipRow {
                if anyFilter {
                    DrinkChip(title: "Clear all", symbol: "xmark") { withAnimation(.snappy) { spirits = []; ingredients = [] } }
                }
                ForEach(CocktailBrowseChoice.spirits) { spirit in
                    DrinkChip(title: spirit.title, selected: spirits.contains(spirit)) { toggle(spirit, in: $spirits) }
                }
            }
            chipRow {
                if typedIsNew {
                    DrinkChip(title: "Add “\(text)”", symbol: "plus") {
                        withAnimation(.snappy) { ingredients.append(.ingredient(named: text)) }
                        query = ""
                    }
                }
                ForEach(ingredients) { item in
                    DrinkChip(title: item.title, selected: true, symbol: "xmark") { toggle(item, in: $ingredients) }
                }
                ForEach(offered) { item in
                    DrinkChip(title: item.title) {
                        toggle(item, in: $ingredients)
                        if !text.isEmpty, item.title.localizedCaseInsensitiveContains(text) { query = "" }
                    }
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func chipRow<Chips: View>(@ViewBuilder _ chips: () -> Chips) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) { chips() }.padding(.horizontal, margin)
            }
        }
    }

    private var shelves: some View {
        VStack(alignment: .leading, spacing: 28) {
            let favorites = library.favoriteDrinks
            if !favorites.isEmpty {
                shelf("Favorites", favorites)
            }
            spiritShelves
        }
    }

    private func shelf(_ title: String, _ list: [CocktailSummary]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            NavigationLink { DrinkListPage(title: title, drinks: list, controller: drinks) } label: {
                HStack(spacing: 4) {
                    Text(title).appFont(.title2, weight: .bold)
                    Image(systemName: "chevron.right").appFont(.subheadline, weight: .semibold).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, margin)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            DrinkCardShelf(drinks: Array(list.prefix(24)), margin: margin, controller: drinks)
        }
    }

    @ViewBuilder
    private var spiritShelves: some View {
        switch drinks.shelves {
        case .loading:
            DrinkShelvesSkeleton()
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't Load Drinks", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") { Task { await drinks.loadShelves() } }
            }
        case .loaded(let all):
            let shown = spirits.isEmpty || !searching ? all : all.filter { spirits.contains($0.choice) }
            VStack(alignment: .leading, spacing: 28) {
                ForEach(shown) { spirit in shelf(spirit.choice.title, spirit.drinks) }
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        switch drinks.state {
        case .loading:
            DrinkCardGridSkeleton()
        case .failed(let message):
            ContentUnavailableView {
                Label("Couldn't Load Drinks", systemImage: "exclamationmark.triangle")
            } description: {
                Text(message)
            } actions: {
                Button("Try Again") {
                    Task {
                        if ingredients.isEmpty { await drinks.search(text) } else { await drinks.filter(spirits: spirits, ingredients: ingredients, text: text) }
                    }
                }
            }
        case .loaded(let found) where found.isEmpty:
            if ingredients.isEmpty {
                ContentUnavailableView.search(text: text)
            } else {
                ContentUnavailableView("No Drinks", systemImage: "wineglass", description: Text("Nothing has \(ingredients.map(\.title).formatted(.list(type: .and))). Try removing one."))
            }
        case .loaded(let found):
            VStack(alignment: .leading, spacing: 4) {
                Text(summary(found.count)).appFont(.subheadline).foregroundStyle(.secondary).padding(.horizontal, margin)
                DrinkCardGrid(drinks: found, controller: drinks).padding(.horizontal, margin)
            }
        }
    }

    private func summary(_ count: Int) -> String {
        let noun = count == 1 ? "drink" : "drinks"
        let parts = spirits.map(\.title) + ingredients.map(\.title)
        if !parts.isEmpty { return "\(count) \(noun) with \(parts.joined(separator: " + "))" }
        return "\(count) \(noun) matching “\(text)”"
    }
}

#if os(iOS)
private extension View {
    func drinksSearch(_ query: Binding<String>) -> some View {
        searchable(text: query, prompt: "Search drinks or ingredients").searchToolbarBehavior(.minimize)
    }
}
#else
private extension View {
    /// A Mac window has one search for every page, so its drinks search is a field in the page instead.
    func drinksSearch(_ query: Binding<String>, focused: FocusState<Bool>.Binding) -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            TextField("Search drinks or ingredients", text: query)
                .textFieldStyle(.roundedBorder)
                .focused(focused)
                .padding(.horizontal)
                .padding(.vertical, 8)
        }
    }
}
#endif

/// A filter chip on Liquid Glass; a picked one is tinted with the accent.
struct DrinkChip: View {
    @Environment(\.appAccent) private var accent
    let title: String
    var selected = false
    var symbol: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                if let symbol { Image(systemName: symbol).appFont(.caption, weight: .bold) }
            }
            .appFont(.subheadline, weight: .medium)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(selected ? Color.white : Color.primary)
            .glassEffect(selected ? .regular.tint(accent).interactive() : .regular.interactive(), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

private let drinkURLPrefix = "https://www.thecocktaildb.com/drink/"

extension RecipeLibrary {
    func savedDrink(_ id: String) -> Recipe? {
        let url = drinkURLPrefix + id
        return recipes.first { $0.sourceURL == url }
    }

    /// Drinks saved from TheCocktailDB that are hearted, as cards.
    var favoriteDrinks: [CocktailSummary] {
        recipes.compactMap { recipe in
            guard recipe.isFavorite, let url = recipe.sourceURL, url.hasPrefix(drinkURLPrefix) else { return nil }
            return CocktailSummary(
                id: String(url.dropFirst(drinkURLPrefix.count)), name: recipe.title,
                imageURL: recipe.imageURL.flatMap(URL.init(string:)), ingredients: recipe.ingredients
            )
        }
        .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Hearts a drink, saving it to the library first when it isn't there; hearts it again to unfavorite.
    func toggleFavoriteDrink(_ drink: CocktailSummary, using drinks: DrinksController) async {
        if let saved = savedDrink(drink.id) {
            await setFavorite(saved, !saved.isFavorite)
            return
        }
        guard let cocktail = try? await drinks.cocktail(drink.id) else { return }
        var recipe = cocktail.recipe
        recipe.id = CocktailSummary(cocktail).zoomID
        recipe.isFavorite = true
        var photo = cocktail.localPhotoURL.flatMap { try? Data(contentsOf: $0) }
        if photo == nil, let url = cocktail.imageURL { photo = try? await URLSession.shared.data(from: url).0 }
        _ = await add(ImportResult(recipe: recipe, imageData: photo))
    }
}

extension CocktailSummary {
    /// The zoom registry key shared by a drink's cards and its page.
    var zoomID: UUID { FeedEntry.zoomID(for: URL(string: "https://www.thecocktaildb.com/drink/\(id)")!) }
}

/// One drink as the app's shared photo card, with the start of its ingredients under the name and a heart to favorite it.
struct DrinkCard: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.appAccent) private var accent
    let drink: CocktailSummary
    var aspectRatio: CGFloat = 1
    var place = "drinkCard"
    var controller: DrinksController?
    @State private var pendingFavorite: Bool?

    var body: some View {
        let saved = library.savedDrink(drink.id)
        let favorite = pendingFavorite ?? (saved?.isFavorite == true)
        PhotoCard(title: drink.name, aspectRatio: aspectRatio) {
            Color.secondary.opacity(0.12).overlay {
                if let saved, library.hasImage(saved.id) {
                    RecipeImageView(recipe: saved)
                } else {
                    DrinkPhoto(local: drink.localPhotoURL, remote: drink.imageURL)
                }
            }
        } detail: {
            if !drink.ingredients.isEmpty {
                Text(drink.ingredients.joined(separator: ", ")).appFont(.caption).foregroundStyle(.white.opacity(0.85)).lineLimit(2)
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                pendingFavorite = !favorite
                Task {
                    await library.toggleFavoriteDrink(drink, using: controller ?? DrinksController())
                    pendingFavorite = nil
                }
            } label: {
                Image(systemName: favorite ? "heart.fill" : "heart")
                    .appFont(.subheadline, weight: .semibold)
                    .foregroundStyle(favorite ? Color.white : Color.primary)
                    .contentTransition(.symbolEffect(.replace))
                    .symbolEffect(.bounce, options: .speed(1.4), value: favorite)
                    .frame(width: 36, height: 36)
                    .glassEffect(favorite ? .regular.tint(accent).interactive() : .regular.interactive(), in: Circle())
                    .scaleEffect(favorite ? 1 : 0.94)
            }
            .buttonStyle(.plain)
            .animation(.spring(response: 0.35, dampingFraction: 0.55), value: favorite)
            .sensoryFeedback(.impact(weight: .medium), trigger: favorite)
            .padding(10)
            .accessibilityLabel(favorite ? "Remove Favorite" : "Favorite")
        }
        .recipeZoomSource(drink.zoomID, in: place, cornerRadius: PhotoCard<EmptyView, EmptyView>.cornerRadius)
    }
}

/// Drinks whose name or ingredients match a library search, as their own shelf.
struct DrinkSearchShelf: View {
    let query: String
    var margin: CGFloat = 16
    @StateObject private var drinks = DrinksController()
    @State private var found: [CocktailSummary] = []

    var body: some View {
        Group {
            if !found.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Drinks").appFont(.title2, weight: .bold).accessibilityAddTraits(.isHeader)
                        .padding(.horizontal, margin)
                    Text("With “\(query)” in the name or ingredients").appFont(.subheadline).foregroundStyle(.secondary)
                        .padding(.horizontal, margin)
                    DrinkCardShelf(drinks: Array(found.prefix(20)), margin: margin, cardWidth: 240, place: "drinkSearch", controller: drinks)
                }
            }
        }
        .task(id: query) {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled else { return }
            let matches = await drinks.matching(query)
            if !Task.isCancelled { withAnimation(.snappy) { found = matches } }
        }
    }
}

/// A row of drink cards that scrolls sideways one card at a time. Without `open`, a card pushes its drink onto the stack.
struct DrinkCardShelf: View {
    let drinks: [CocktailSummary]
    var margin: CGFloat = 16
    var cardWidth: CGFloat = 280
    var place = "drinkShelf"
    var controller: DrinksController?
    var open: ((CocktailSummary) -> Void)?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(alignment: .top, spacing: 16) {
                ForEach(drinks) { drink in
                    if let open {
                        Button { open(drink) } label: { DrinkCard(drink: drink, place: place, controller: controller).frame(width: cardWidth) }.buttonStyle(.plain)
                    } else if let controller {
                        NavigationLink { DrinkPage(drinks: controller, id: drink.id) } label: { DrinkCard(drink: drink, place: place, controller: controller).frame(width: cardWidth) }
                            .buttonStyle(.plain)
                    }
                }
            }
            .scrollTargetLayout()
            .padding(.vertical, 12)
        }
        .contentMargins(.horizontal, margin, for: .scrollContent)
        .scrollTargetBehavior(.viewAligned)
    }
}

private struct DrinkCardGrid: View {
    let drinks: [CocktailSummary]
    let controller: DrinksController

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16)], spacing: 16) {
            ForEach(drinks) { drink in
                NavigationLink { DrinkPage(drinks: controller, id: drink.id) } label: { DrinkCard(drink: drink, aspectRatio: 1.2, controller: controller) }
                    .buttonStyle(.plain)
            }
        }
    }
}

/// Every drink on a shelf.
struct DrinkListPage: View {
    let title: String
    let drinks: [CocktailSummary]
    let controller: DrinksController

    var body: some View {
        ScrollView { DrinkCardGrid(drinks: drinks, controller: controller).padding() }
            .themedCanvas()
            .navigationTitle(title)
    }
}

let placeholderDrinks = (0..<4).map { CocktailSummary(id: "\($0)", name: "A drink name", ingredients: ["Ingredient, another"]) }

/// Shelves that are still loading.
struct DrinkShelvesSkeleton: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Spirit").appFont(.title2, weight: .bold).padding(.horizontal)
            DrinkCardShelf(drinks: placeholderDrinks) { _ in }
        }
        .loadingPlaceholder()
        .allowsHitTesting(false)
    }
}

/// Result cards that are still loading.
struct DrinkCardGridSkeleton: View {
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 16)], spacing: 16) {
            ForEach(placeholderDrinks) { DrinkCard(drink: $0, aspectRatio: 1.2) }
        }
        .padding(.horizontal)
        .loadingPlaceholder()
        .allowsHitTesting(false)
    }
}

/// A drink's photo from the copy saved on this device, or from TheCocktailDB when there isn't one.
struct DrinkPhoto: View {
    let local: URL?
    let remote: URL?

    var body: some View {
        if let image = local.flatMap(Self.thumbnail) {
            Image(decorative: image, scale: 1).resizable().scaledToFill()
        } else if let remote {
            AsyncImage(url: remote) { $0.resizable().scaledToFill() } placeholder: { Color.clear }
        } else {
            Image(systemName: "wineglass").appFont(.largeTitle).foregroundStyle(.tertiary)
        }
    }

    private static func thumbnail(_ url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 480,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }
}

/// One drink in the app's recipe preview, with Favorite saving it to your recipes; a drink already in your library opens as your own recipe.
struct DrinkPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    @ObservedObject var drinks: DrinksController
    let id: String
    @State private var loaded: Loaded?
    @State private var failure: String?
    @State private var adding = false

    private struct Loaded {
        let cocktail: Cocktail
        let recipe: Recipe
        let photo: Data?

        init(_ cocktail: Cocktail) {
            self.cocktail = cocktail
            var recipe = cocktail.recipe
            recipe.id = CocktailSummary(cocktail).zoomID
            self.recipe = recipe
            photo = cocktail.localPhotoURL.flatMap { try? Data(contentsOf: $0) }
        }
    }

    /// A drink already looked up shows at once; `failure` starts the page on its error, for snapshots.
    init(drinks: DrinksController, id: String, failure: String? = nil) {
        self.drinks = drinks
        self.id = id
        _loaded = State(initialValue: drinks.cached(id).map(Loaded.init))
        _failure = State(initialValue: failure)
    }

    var body: some View {
        Group {
            if let loaded {
                let saved = library.recipes.first { $0.sourceURL == loaded.cocktail.sourceURL }
                RecipeDetailView(
                    recipe: saved ?? loaded.recipe, previewSave: saved == nil ? { add(loaded) } : nil, previewImage: loaded.photo,
                    previewSaveTitle: "Favorite", previewSaveSymbol: "heart", previewSavedTitle: "Favorited", previewSavedSymbol: "heart.fill", previewSaved: saved != nil
                )
            } else if let failure {
                ContentUnavailableView {
                    Label("Couldn't Load This Drink", systemImage: "exclamationmark.triangle")
                } description: {
                    Text(failure)
                } actions: {
                    Button("Try Again") { Task { await load() } }
                }
            } else {
                RecipeDetailSkeleton()
            }
        }
        .recipeZoomDestination(CocktailSummary(id: id, name: "").zoomID)
        .task(id: id) {
            guard !drinks.isSeeded, loaded == nil else { return }
            await load()
        }
    }

    private func load() async {
        failure = nil
        do {
            guard let cocktail = try await drinks.cocktail(id) else {
                failure = "This drink isn't on TheCocktailDB anymore."
                return
            }
            loaded = Loaded(cocktail)
        } catch {
            failure = error.localizedDescription
        }
    }

    private func add(_ loaded: Loaded) {
        guard !adding else { return }
        adding = true
        Task {
            var photo = loaded.photo
            if photo == nil, let url = loaded.cocktail.imageURL { photo = try? await URLSession.shared.data(from: url).0 }
            var recipe = loaded.recipe
            recipe.isFavorite = true
            _ = await library.add(ImportResult(recipe: recipe, imageData: photo))
            adding = false
        }
    }
}

#if os(iOS)
/// The favorite drinks as a row of cards for the Recipes home.
struct HomeDrinksShelf: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.openRecipesRoute) private var openRoute
    @StateObject private var drinks = DrinksController()
    let margin: CGFloat
    var cardWidth: CGFloat = 260
    /// Fixed cards for previews and snapshots, in place of the library's favorites.
    var cards: [CocktailSummary]?

    var body: some View {
        DrinkCardShelf(drinks: cards ?? library.favoriteDrinks, margin: margin, cardWidth: cardWidth, place: "homeDrink", controller: drinks) {
            openRoute(.drink($0.id))
        }
    }
}
#endif
