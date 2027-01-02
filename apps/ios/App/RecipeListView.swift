import RecipeKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

struct ScanDraft: Identifiable {
    let id = UUID()
    let recipe: Recipe
    var text: String?
    var textTitle = "Scanned text"
    var notice: String?
    var imageData: Data?
    var stepImages: [Data?] = []
}

struct RecipeListView: View {
    @EnvironmentObject private var library: RecipeLibrary
    #if os(macOS)
    @EnvironmentObject private var router: AppRouter
    #endif
    @Binding var collection: RecipeCollection
    @Binding var selection: Recipe.ID?

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @State private var editing: Recipe?

    private var usesGrid: Bool {
        #if os(iOS)
        return sizeClass == .regular
        #else
        return true
        #endif
    }

    var body: some View {
        if case .category(let path) = collection {
            ShelfPage(path: path, selection: $selection).id(path)
        } else {
            content
                .navigationTitle(collection.title)
                .recipeActions(selection: $selection)
                .panel(item: $editing) { recipe in
                    RecipeEditorView(recipe: recipe) { saved, image, steps in Task { await library.save(saved, image: image, steps: steps) } }
                }
        }
    }

    @ViewBuilder
    private var content: some View {
        if usesGrid { recipeGrid } else { recipeList }
    }

    private var items: [Recipe] { collection.filter(library.recipes) }

    private var recipeList: some View {
        let items = items
        return List(selection: $selection) {
            Section {
                ForEach(items) { recipe in
                    RecipeCard(recipe: recipe)
                    .tag(recipe.id)
                    .themedRow()
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .recipeSwipeActions(for: recipe)
                    .draggable(RecipeDragItem(id: recipe.id))
                    .contextMenu { recipeMenu(recipe) }
                }
            }
            .listSectionSeparator(.hidden, edges: .top)
        }
        .listStyle(.plain)
        .themedCanvas()
        .animation(.snappy, value: items.map(\.id))
        .overlay { emptyState }
    }

    @ViewBuilder
    private var emptyState: some View {
        if library.recipes.isEmpty {
            EmptyLibraryView()
        } else if items.isEmpty {
            EmptyStateView(symbol: "tray", food: FoodMatcher.food(forShelf: collection.title) ?? .bowl, title: collection.title, message: "No recipes here yet.")
        }
    }

    @ViewBuilder
    private func recipeMenu(_ recipe: Recipe) -> some View {
        RecipeQuickActions(recipe: recipe)
        Button("Edit", systemImage: "pencil") {
            #if os(macOS)
            router.editRecipeID = recipe.id
            selection = recipe.id
            #else
            editing = recipe
            #endif
        }
    }

    /// Wide screens: photo cards in a grid. Opening a recipe takes over the screen.
    private var recipeGrid: some View {
        let items = items
        return ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                if !items.isEmpty {
                    GridSection(title: nil, minimum: 260, spacing: 20) {
                        ForEach(items) { recipe in
                            Button { selection = recipe.id } label: { RecipeCard(recipe: recipe) }
                                .buttonStyle(.plain)
                                .draggable(RecipeDragItem(id: recipe.id))
                                .contextMenu { recipeMenu(recipe) }
                        }
                    }
                }
            }
            .padding(24)
        }
        .themedCanvas()
        .animation(.snappy, value: items.map(\.id))
        .overlay { emptyState }
    }
}

/// Shown in place of the recipes: shimmering rows until the first load finishes, then the empty library.
struct EmptyLibraryView: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.addRecipeItems) private var addRecipeItems

    var body: some View {
        if library.isLoaded {
            EmptyStateView(symbol: "book.closed", food: .cookie, title: "No recipes yet",
                           message: "Save one from Safari, scan a cookbook page, or write your own.") {
                if let addRecipeItems {
                    Menu("Add a Recipe") { addRecipeItems }
                        .menuStyle(.button)
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                }
            }
        } else if let message = library.errorMessage {
            EmptyStateView(symbol: "exclamationmark.triangle", title: "Couldn't load recipes", message: message)
        } else {
            RecipeRowsSkeleton()
                .padding(.top, 16)
                .accessibilityHidden(true)
                .environment(\.holdsShimmer, library.countedLoad != nil)
                .overlay(alignment: .top) { if library.isFirstRead { syncStatus.padding(.top, 72) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var syncStatus: some View {
        VStack(spacing: 6) {
            if let load = library.countedLoad { CarrotCount(done: load.done, total: load.total, size: 200).padding(.bottom, 6) }
            Text("Syncing recipes…").appFont(.headline)
            if let detail = progressDetail {
                Text(detail)
                    .appFont(.subheadline)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: library.loadProgress)
            }
        }
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .shadow(color: .black.opacity(0.12), radius: 16, y: 6)
        .accessibilityElement(children: .combine)
    }

    private var progressDetail: String? {
        guard let progress = library.loadProgress, progress.total > 0 else { return nil }
        let noun = progress.total == 1 ? "recipe" : "recipes"
        if progress.done == 0 { return "Found \(progress.total) \(noun)" }
        return "\(progress.done) of \(progress.total) \(noun) downloaded"
    }
}

private struct TagScanModifier: ViewModifier {
    @EnvironmentObject private var library: RecipeLibrary

    func body(content: Content) -> some View {
        content.sheet(item: Binding(get: { library.tagScans.first }, set: { if $0 == nil { library.finishTagScan() } })) { scan in
            CategoryScanSheet(category: scan.tag, candidates: scan.candidates)
        }
    }
}

extension View {
    /// Offers to file other recipes under a tag as soon as it is created.
    func tagScanSheet() -> some View { modifier(TagScanModifier()) }
}

/// Recipes elsewhere in the library that look like they belong in a category, to tick and file in one go.
struct CategoryScanSheet: View {
    @EnvironmentObject private var library: RecipeLibrary
    @SheetDismiss private var dismiss
    let category: String
    let candidates: [Recipe]
    @State private var chosen: Set<UUID>

    init(category: String, candidates: [Recipe]) {
        self.category = category
        self.candidates = candidates
        _chosen = State(initialValue: Set(candidates.map(\.id)))
    }

    var body: some View {
        NavigationStack {
            List(candidates) { recipe in
                Toggle(isOn: Binding(
                    get: { chosen.contains(recipe.id) },
                    set: { if $0 { chosen.insert(recipe.id) } else { chosen.remove(recipe.id) } }
                )) { RecipeRow(recipe: recipe) }
                .themedRow()
            }
            .listStyle(.plain)
            .themedCanvas()
            .overlay {
                if candidates.isEmpty {
                    EmptyStateView(symbol: "checkmark.circle", title: "Nothing to add", message: "No other recipes look like they belong in \(CategoryTree.displayName(category)).")
                }
            }
            .panelTitle("Add to \(CategoryTree.components(category).last ?? category)")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { CancelButton() }
                ToolbarItem(placement: .confirmationAction) {
                    ConfirmButton(title: chosen.isEmpty ? "Add" : "Add \(chosen.count)", isDisabled: chosen.isEmpty) {
                        Haptic.drop.play()
                        Task {
                            for id in chosen { await library.addTag(id, to: category) }
                            dismiss()
                        }
                    }
                }
            }
        }
        #if os(macOS)
        .sheetFrame(minWidth: 420, minHeight: 480)
        #endif
    }
}

/// A titled, adaptive grid: folder tiles on the Recipes home, subcategories and cards in a category.
/// On an unfolded Duo each page gets its own columns, so no tile sits on the fold.
struct GridSection<Content: View>: View {
    let title: String?
    let minimum: CGFloat
    let spacing: CGFloat
    var takesCategories = false
    @ViewBuilder let content: Content
    @State private var space = GridSpace(width: 0, fold: nil)

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title {
                if takesCategories { SectionHeader(title: title).categoryRootDrop() } else { SectionHeader(title: title) }
            }
            LazyVGrid(columns: columns, spacing: spacing) { content }
                .onGeometryChange(for: GridSpace.self) { GridSpace(width: $0.size.width, fold: $0.verticalFold) } action: { space = $0 }
        }
    }

    private var columns: [GridItem] {
        guard let fold = space.fold else { return [GridItem(.adaptive(minimum: minimum), spacing: spacing)] }
        let leading = page(fold.minX - spacing / 2), trailing = page(space.width - fold.maxX - spacing / 2)
        let leadingItems = (0..<leading.count).map { index in
            GridItem(.fixed(leading.width), spacing: index == leading.count - 1 ? fold.width + spacing : spacing)
        }
        return leadingItems + Array(repeating: GridItem(.fixed(trailing.width), spacing: spacing), count: trailing.count)
    }

    private func page(_ width: CGFloat) -> (count: Int, width: CGFloat) {
        let count = max(1, Int((width + spacing) / (minimum + spacing)))
        return (count, (width - CGFloat(count - 1) * spacing) / CGFloat(count))
    }
}

private struct GridSpace: Equatable {
    var width: CGFloat
    var fold: CGRect?
}

extension EnvironmentValues {
    /// The ways to add a recipe, as menu items, where a page offers them.
    @Entry var addRecipeItems: AnyView?
}

struct FindRecipesAction {
    let title: String
    /// What else the page offers, under the same menu.
    var more: AnyView?
    let perform: () -> Void
}

/// Everything for adding recipes: the toolbar, the new/import/scan flows, and their sheets.
private struct RecipeActionsModifier: ViewModifier {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSize
    #endif
    @Binding var selection: Recipe.ID?
    var findRecipes: FindRecipesAction?
    var addsAtTrailing = false
    var addsBesideSearch = false
    /// On a short screen Add and search go to the top, where they cover none of the page.
    var movesUpWhenShort = false

    @State private var showingNew = false
    @State private var showingImport = false
    @State private var sample: (recipe: SampleRecipe, photo: Data?)?
    @State private var showingFileImporter = false
    @State private var showingScanner = false
    @State private var draft: ScanDraft?
    @State private var scanning: Task<Void, Never>?
    @State private var page = (number: 0, of: 0)
    @State private var hasRead = false
    @State private var scanError: String?

    func body(content: Content) -> some View {
        actions(content)
    }

    /// On Mac a new recipe and an import's preview take the page's place instead of opening over it.
    private var opensInPlace: Bool {
        #if os(macOS)
        true
        #else
        false
        #endif
    }

    private var isInPlace: Bool { opensInPlace && (showingNew || draft != nil) }

    @ViewBuilder
    private func page(_ content: Content) -> some View {
        if opensInPlace, showingNew {
            newRecipeEditor(closeInline: { showingNew = false })
        } else if opensInPlace, let draft {
            ImportPreviewSheet(draft: draft, closeInline: { self.draft = nil }) { saved in
                selection = saved.id
                offerUpNext(saved)
            }
            .id(draft.id)
        } else {
            content
        }
    }

    private func newRecipeEditor(closeInline: (() -> Void)?) -> some View {
        RecipeEditorView(recipe: Recipe(title: ""), closeInline: closeInline) { saved, image, steps in
            Task { await library.save(saved, image: image, steps: steps) }
            selection = saved.id
        }
    }

    private func actions(_ content: Content) -> some View {
        page(content)
        .environment(\.addRecipeItems, AnyView(addItems))
        .environment(\.addRecipe, AddRecipeAction(pasteLink: { showingImport = true }, scan: startScan, importSample: { sample = ($0, $1); showingImport = true }))
        .overlay {
            Waiting(isWorking: scanning != nil, hasFailed: !hasRead, ending: PotMotion.closing) { since, ended in
                ScanWaiting(page: page.number, of: page.of, since: since, ended: ended) { scanning?.cancel(); scanning = nil }
            }
        }
        .toolbar {
            if isInPlace {
            } else if let findRecipes {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Menu { addItems } label: { Label("Add Recipe", systemImage: "square.and.pencil") }
                        Button("Find Recipes for \(findRecipes.title)", systemImage: "sparkle.magnifyingglass", action: findRecipes.perform)
                        findRecipes.more
                    } label: { Label("More", systemImage: "ellipsis") }
                    .tint(.primary)
                }
            } else if addsBesideSearch {
                #if os(iOS)
                if movesUpWhenShort, verticalSize == .compact {
                    ToolbarItem(placement: .topBarTrailing) {
                        Menu { addItems } label: { Label("Add Recipe", systemImage: "square.and.pencil") }
                    }
                    DefaultToolbarItem(kind: .search, placement: .topBarTrailing)
                } else {
                    ToolbarItem(placement: .bottomBar) {
                        Menu { addItems } label: { Label("Add Recipe", systemImage: "square.and.pencil") }
                    }
                    ToolbarSpacer(.flexible, placement: .bottomBar)
                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                }
                #endif
            } else {
                ToolbarItem(placement: addPlacement) {
                    Menu { addItems } label: { Label("Add Recipe", systemImage: "square.and.pencil") }
                }
            }
        }
        .onChange(of: router.reminder, initial: true) { _, kind in
            guard kind == .addRecipe else { return }
            showingImport = true
            router.reminder = nil
        }
        .panel(isPresented: opensInPlace ? .constant(false) : $showingNew) { newRecipeEditor(closeInline: nil) }
        .panel(isPresented: $showingImport, onDismiss: { sample = nil }) {
            ImportURLView(
                link: sample?.recipe.link,
                importer: sample.map { sample in
                    let (recipe, photo) = sample
                    return { url, progress in
                        var result = try await RecipeImporter.importResult(from: url, progress: progress)
                        result.recipe.title = recipe.name
                        if recipe.photo != nil, let photo { result.imageData = photo }
                        return result
                    }
                },
                onReview: { result in
                    draft = ScanDraft(
                        recipe: library.filed(result.recipe), text: result.sourceText, textTitle: result.sourceTitle,
                        notice: result.message, imageData: result.imageData, stepImages: result.stepImageData
                    )
                },
                onOpen: { selection = $0.id }
            )
        }
        .panel(item: opensInPlace ? .constant(nil) : $draft) { draft in
            ImportPreviewSheet(draft: draft) { saved in
                selection = saved.id
                offerUpNext(saved)
            }
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showingScanner) {
            DocumentScanner(
                onFinish: { images in
                    showingScanner = false
                    scan { reading in try RecipeScanner.recognizeText(in: images) { reading($0, images.count) } }
                },
                onCancel: { showingScanner = false }
            )
            .ignoresSafeArea()
        }
        #endif
        .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.image, .pdf]) { result in
            guard case .success(let url) = result else { return }
            scan { reading in
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                let images = try RecipeScanner.images(from: url)
                return try RecipeScanner.recognizeText(in: images) { reading($0, images.count) }
            }
        }
        .alert("Couldn't Scan", isPresented: Binding(get: { scanError != nil }, set: { if !$0 { scanError = nil } })) {
            Button("OK") { scanError = nil }
        } message: {
            Text(scanError ?? "")
        }
    }

    private var addPlacement: ToolbarItemPlacement {
        #if os(iOS)
        addsAtTrailing ? .primaryAction : .topBarLeading
        #else
        .primaryAction
        #endif
    }

    @ViewBuilder
    private var addItems: some View {
        Button("Paste a Link…", systemImage: "link") { showingImport = true }
        #if os(iOS)
        Menu("From a Photo or PDF", systemImage: "doc.viewfinder") {
            Button("Scan with Camera", systemImage: "camera.viewfinder", action: startScan)
            Button("Choose a File", systemImage: "folder") { showingFileImporter = true }
        }
        #else
        Button("From a Photo or PDF…", systemImage: "doc.viewfinder") { showingFileImporter = true }
        #endif
        Button("Write Your Own", systemImage: "pencil.line") { showingNew = true }
    }

    private func startScan() {
        #if os(iOS)
        if DocumentScanner.isAvailable { showingScanner = true } else { scanError = "Scanning needs a device with a camera." }
        #else
        showingFileImporter = true
        #endif
    }

    private func offerUpNext(_ recipe: Recipe) {
        guard !recipe.wantToCook, !recipe.isIdea else { return }
        ToastCenter.shared.show("Added to My Recipes", offering: "Add to Up Next") {
            await library.setQueued(library.recipe(id: recipe.id) ?? recipe, true)
        }
    }

    private func scan(_ recognize: @escaping @Sendable (_ reading: @escaping @Sendable (Int, Int) -> Void) throws -> String) {
        (page, hasRead) = ((0, 0), false)
        scanning = Task {
            let work = Task.detached {
                Result { try recognize { number, count in Task { @MainActor in page = (number, count) } } }
            }
            let result = await withTaskCancellationHandler { await work.value } onCancel: { work.cancel() }
            guard !Task.isCancelled else { return }
            scanning = nil
            switch result {
            case .success(let text):
                let recipe = RecipeTextParser.parse(text)
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    scanError = "No text found."
                } else {
                    hasRead = true
                    let complete = !recipe.title.isEmpty && !recipe.ingredients.isEmpty && !recipe.steps.isEmpty
                    draft = ScanDraft(recipe: recipe.standardized(), text: text,
                                      notice: complete ? nil : "Only part of a recipe was read. Tap Edit to fill in the rest.")
                }
            case .failure(let error):
                scanError = error.localizedDescription
            }
        }
    }
}

/// A photo or PDF being read, and a way out of it.
struct ScanWaiting: View {
    let page: Int
    let of: Int
    let since: Date
    var ended: Date?
    let stop: () -> Void

    var body: some View {
        PotWaiting(title: "Reading the recipe", detail: of > 1 ? "Page \(page) of \(of)" : nil, size: 200, since: since, ended: ended) {
            Button("Stop", action: stop).buttonStyle(.bordered).buttonBorderShape(.capsule).controlSize(.large)
        }
        .padding(24)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .padding(20)
    }
}

extension View {
    /// `addsBesideSearch` puts Add at the bottom left with the search button at the bottom right, on iPhone.
    func recipeActions(selection: Binding<Recipe.ID?>, findRecipes: FindRecipesAction? = nil, addsAtTrailing: Bool = false,
                       addsBesideSearch: Bool = false, movesUpWhenShort: Bool = false) -> some View {
        modifier(RecipeActionsModifier(selection: selection, findRecipes: findRecipes, addsAtTrailing: addsAtTrailing,
                                       addsBesideSearch: addsBesideSearch, movesUpWhenShort: movesUpWhenShort))
    }
}

enum RecipesRoute: Hashable {
    case collection(RecipeCollection)
    case recipe(UUID)
    /// A tag's own home page.
    case tag(String)
    /// Every recipe, from the home's View All.
    case allRecipes
    case feeds
    /// Discover with one friend's cookbook chosen.
    case cookbook(UUID)
    case feedPost(FeedEntry)
    case plan
    case groceries
    case homeSettings
    case drinks
    case drink(String)
}

private struct OpenRecipesRouteKey: EnvironmentKey {
    static let defaultValue: (RecipesRoute) -> Void = { _ in }
}

extension EnvironmentValues {
    /// Pushes onto the Recipes stack from views that can't use a `NavigationLink`, like tiles inside a list row.
    var openRecipesRoute: (RecipesRoute) -> Void {
        get { self[OpenRecipesRouteKey.self] }
        set { self[OpenRecipesRouteKey.self] = newValue }
    }
}

struct CategoryRow: View {
    @EnvironmentObject private var library: RecipeLibrary
    let node: CategoryNode

    var body: some View {
        NavigationLink(value: RecipesRoute.collection(.category(node.path))) {
            LabeledContent {
                Text("\(RecipeCollection.category(node.path).filter(library.recipes).count)").foregroundStyle(.secondary).monospacedDigit()
            } label: {
                Label(node.name, systemImage: node.children.isEmpty ? "tag" : "folder")
            }
        }
        // The row background only reaches the list from the outermost modifier.
        .categoryDragAndDrop(node.path)
        .themedRow(raised: true)
    }
}

/// A collection, category or Discover to open, as a tile.
struct FolderTile: View {
    @EnvironmentObject private var library: RecipeLibrary
    private let route: RecipesRoute
    private let title: String
    private let detail: String?
    private let symbol: String
    private let categoryPath: String?

    init(route: RecipesRoute, title: String, detail: String?, symbol: String) {
        self.route = route
        self.title = title
        self.detail = detail
        self.symbol = symbol
        categoryPath = nil
    }

    var body: some View {
        NavigationLink(value: route) {
            LinkTile(symbol: symbol, title: title, detail: detail)
        }
        .buttonStyle(.plain)
        .categoryDragAndDrop(categoryPath, axis: .horizontal)
    }
}

extension FolderTile {
    init(collection: RecipeCollection, symbol: String? = nil, recipes: [Recipe]) {
        let count = collection.filter(recipes).count
        route = .collection(collection)
        title = collection.title
        detail = count == 1 ? "1 recipe" : "\(count) recipes"
        self.symbol = symbol ?? collection.symbol
        if case .category(let path) = collection { categoryPath = path } else { categoryPath = nil }
    }
}


extension View {
    /// Keeps the search field visible at the top on iPhone instead of scrolling away with the list.
    func persistentSearch(text: Binding<String>, prompt: String) -> some View {
        #if os(iOS)
        searchable(text: text, placement: .navigationBarDrawer(displayMode: .always), prompt: prompt)
        #else
        searchable(text: text, prompt: prompt)
        #endif
    }
}

/// One piece of the line under a recipe's title. Settings picks which ones show.
enum RecipeDetail: String, CaseIterable {
    case rating, favorite, upNext, tags, time, lastMade

    static let defaults: [RecipeDetail] = [.rating, .favorite, .upNext, .tags]

    static func parse(_ raw: String) -> Set<RecipeDetail> {
        Set(raw.split(separator: ",").compactMap { RecipeDetail(rawValue: String($0)) })
    }

    static func raw(_ details: some Sequence<RecipeDetail>) -> String {
        allCases.filter(Set(details).contains).map(\.rawValue).joined(separator: ",")
    }

    var title: String {
        switch self {
        case .rating: "Rating"
        case .favorite: "Favorite"
        case .upNext: "Up Next"
        case .tags: "Tags"
        case .time: "Total time"
        case .lastMade: "Last made"
        }
    }

    var symbol: String {
        switch self {
        case .rating: "star"
        case .favorite: "heart"
        case .upNext: "text.line.first.and.arrowtriangle.forward"
        case .tags: "tag"
        case .time: "clock"
        case .lastMade: "frying.pan"
        }
    }
}

/// The marks and facts under a recipe's title, as chosen in Settings.
struct RecipeFacts: View {
    @AppStorage(AppSettings.Key.recipeDetails) private var raw = RecipeDetail.raw(RecipeDetail.defaults)
    @Environment(\.appAccent) private var accent
    @Environment(\.recipeNotes) private var notes
    let recipe: Recipe
    /// Set over a photo or on paper, where every mark takes the one color that reads there.
    var label: Color?

    var body: some View {
        line
            .appFont(.subheadline, weight: label == nil ? nil : .medium)
            .foregroundStyle(label.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
            .lineLimit(notes == nil ? 1 : 2)
    }

    private var line: Text {
        let groups = [marks, facts].filter { !$0.isEmpty }.map { $0.dropFirst().reduce($0[0]) { $0 + Text("  ") + $1 } }
        guard let first = groups.first else { return Text(verbatim: "") }
        return groups.dropFirst().reduce(first) { $0 + Text("  ·  ").foregroundStyle(separator) + $1 }
    }

    private var isOnPaper: Bool { label != nil && label != .white }

    private var separator: AnyShapeStyle {
        guard let label else { return AnyShapeStyle(.tertiary) }
        return AnyShapeStyle(isOnPaper ? label : label.opacity(0.7))
    }

    private var marks: [Text] {
        let shown = RecipeDetail.parse(raw)
        var marks: [Text] = []
        if shown.contains(.rating), let rating = recipe.rating {
            marks.append(Text("\(Image(systemName: "star.fill")) \(rating)").fontWeight(.semibold).foregroundStyle(.primary))
        }
        if shown.contains(.favorite), recipe.isFavorite {
            marks.append(Text(Image(systemName: "heart.fill")).foregroundStyle(isOnPaper ? label ?? accent : accent))
        }
        if shown.contains(.upNext), recipe.wantToCook {
            marks.append(Text(Image(systemName: "text.line.first.and.arrowtriangle.forward")).foregroundStyle(.primary))
        }
        return marks
    }

    private var facts: [Text] {
        let shown = RecipeDetail.parse(raw)
        var facts: [Text] = []
        if recipe.isIdea { facts.append(Text("Idea")) }
        if let notes {
            facts += notes.map { Text($0) }
        } else {
            if shown.contains(.tags), !recipe.tags.isEmpty {
                facts.append(Text(recipe.tags.map { CategoryTree.components($0).last ?? $0 }.joined(separator: ", ")))
            }
            if shown.contains(.time), let minutes = recipe.totalMinutes { facts.append(Text("\(minutes) min")) }
        }
        if shown.contains(.lastMade), let made = recipe.lastMade {
            facts.append(Text("Made \(made, format: .relative(presentation: .named))"))
        }
        return facts
    }
}

/// A recipe as a card: its photo, or its food on paper when it has none. `detail` gets the color its text is drawn in.
struct RecipePictureCard<Detail: View>: View {
    @EnvironmentObject private var library: RecipeLibrary
    let recipe: Recipe
    @ViewBuilder let detail: (Color) -> Detail

    var body: some View {
        let onPaper = library.isLoaded && !library.hasImage(recipe.id)
        ZStack {
            if onPaper {
                let food = FoodMatcher.match(recipe)
                PaperCard(title: recipe.title, food: food, angle: Food.tilt(for: recipe.id)) { detail(food.paper.label) }.transition(.opacity)
            } else {
                PhotoCard(title: recipe.title) { RecipeImageView(recipe: recipe) } detail: { detail(.white) }.transition(.opacity)
            }
        }
        .animation(Motion.settle, value: onPaper)
    }
}

struct RecipeCard: View {
    let recipe: Recipe

    var body: some View {
        RecipePictureCard(recipe: recipe) { RecipeFacts(recipe: recipe, label: $0) }
        .recipeZoomSource(recipe.id, in: "card", cornerRadius: PhotoCard<EmptyView, EmptyView>.cornerRadius)
        .lands(once: "card.\(recipe.id)", tilt: -3)
    }
}

struct RecipeRow: View {
    let recipe: Recipe

    var body: some View {
        ThumbnailRow(title: recipe.title) {
            RecipeImageView(recipe: recipe)
                .recipeZoomSource(recipe.id, in: "row", cornerRadius: Radius.small)
        } subtitle: {
            RecipeFacts(recipe: recipe)
        }
        .slidesIn(once: "row.\(recipe.id)")
    }
}
