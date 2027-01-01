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
    @Environment(\.discover) private var scope
    @Binding var collection: RecipeCollection
    @Binding var selection: Recipe.ID?

    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif
    @State private var editing: Recipe?
    @State private var scanning = false

    private var browsedCategory: String? {
        if case .category(let path) = collection { path } else { nil }
    }

    private var usesGrid: Bool {
        #if os(iOS)
        return sizeClass == .regular
        #else
        return true
        #endif
    }

    var body: some View {
        content
            .navigationTitle(collection.title)
            .recipeActions(
                selection: $selection,
                findRecipes: browsedCategory != nil && !library.recipes.isEmpty ? FindRecipesAction(title: collection.title) { scanning = true } : nil
            )
            .panel(item: $editing) { recipe in
                RecipeEditorView(recipe: recipe) { saved, image, steps in Task { await library.save(saved, image: image, steps: steps) } }
            }
            .panel(isPresented: $scanning) {
                if let browsedCategory {
                    CategoryScanSheet(category: browsedCategory, candidates: RecipeTags.recipes(fitting: browsedCategory, among: library.recipes))
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if usesGrid { recipeGrid } else { recipeList }
    }

    /// A category on iPhone and iPad is a folder: its subcategories, then the recipes filed directly in it.
    private var items: [Recipe] {
        #if os(iOS)
        if case .category(let path) = collection {
            return library.recipes.filter { recipe in
                recipe.tags.contains { CategoryTree.components($0).count == CategoryTree.components(path).count && CategoryTree.tag($0, isIn: path) }
            }
        }
        #endif
        return collection.filter(library.recipes)
    }

    #if os(iOS)
    private var subcategories: [CategoryNode] {
        guard case .category(let path) = collection else { return [] }
        return CategoryTree.node(at: path, in: library.categoryTree)?.children ?? []
    }
    #endif

    private var hasSubcategories: Bool {
        #if os(iOS)
        !subcategories.isEmpty
        #else
        false
        #endif
    }

    private var recipeList: some View {
        let items = items
        return List(selection: $selection) {
            #if os(iOS)
            if !subcategories.isEmpty {
                Section {
                    ForEach(subcategories) { CategoryRow(node: $0, raised: false) }
                } header: {
                    SectionHeader(title: "Categories")
                }
            }
            #endif
            Section {
                ForEach(items) { recipe in
                    RecipeCard(recipe: recipe)
                    .tag(recipe.id)
                    .themedRow()
                    .listRowSeparator(.hidden)
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .libraryRowActions(for: recipe, removingTagFrom: browsedCategory, readOnly: scope != nil)
                    .contextMenu { recipeMenu(recipe) }
                }
            } header: {
                #if os(iOS)
                if !subcategories.isEmpty, !items.isEmpty { SectionHeader(title: "Recipes") }
                #endif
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
        if library.recipes.isEmpty, let scope {
            DiscoverStatusView(catalog: scope.catalog)
        } else if library.recipes.isEmpty {
            EmptyLibraryView()
        } else if items.isEmpty {
            #if os(iOS)
            if subcategories.isEmpty { EmptyStateView(symbol: "tray", food: FoodMatcher.food(forShelf: collection.title) ?? .bowl, title: collection.title, message: "No recipes here yet.") }
            #else
            EmptyStateView(symbol: "tray", food: FoodMatcher.food(forShelf: collection.title) ?? .bowl, title: collection.title, message: "No recipes here yet.")
            #endif
        }
    }

    @ViewBuilder
    private func recipeMenu(_ recipe: Recipe) -> some View {
        if let scope {
            DiscoverAddButton(catalog: scope.catalog, scope: scope, id: recipe.id)
        } else {
            libraryMenu(recipe)
        }
    }

    @ViewBuilder
    private func libraryMenu(_ recipe: Recipe) -> some View {
        RecipeQuickActions(recipe: recipe)
        Button("Edit", systemImage: "pencil") {
            #if os(macOS)
            router.editRecipeID = recipe.id
            selection = recipe.id
            #else
            editing = recipe
            #endif
        }
        if let browsedCategory {
            Button("Remove Tag", systemImage: "tag.slash") { Task { await library.removeTags(recipe, in: browsedCategory) } }
        }
    }

    /// Wide screens: subcategories and photo cards in a grid. Opening a recipe takes over the screen.
    private var recipeGrid: some View {
        let items = items
        return ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                #if os(iOS)
                if !subcategories.isEmpty {
                    GridSection(title: "Categories", minimum: 240, spacing: 16) {
                        ForEach(subcategories) {
                            FolderTile(collection: .category($0.path), symbol: $0.children.isEmpty ? "tag" : "folder", recipes: library.recipes, scope: scope)
                        }
                    }
                }
                #endif
                if !items.isEmpty {
                    GridSection(title: hasSubcategories ? "Recipes" : nil, minimum: 260, spacing: 20) {
                        ForEach(items) { recipe in
                            Button { selection = recipe.id } label: { RecipeCard(recipe: recipe) }
                                .buttonStyle(.plain)
                                .recipeDrag(recipe, enabled: scope == nil)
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
                .overlay(alignment: .top) { if library.isFirstRead { syncStatus.padding(.top, 72) } }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
    }

    private var syncStatus: some View {
        VStack(spacing: 6) {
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
    let perform: () -> Void
}

/// Everything for adding recipes: the toolbar, the new/import/scan flows, and their sheets.
private struct RecipeActionsModifier: ViewModifier {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var router: AppRouter
    @Environment(\.discover) private var scope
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
    @State private var progressMessage: String?
    @State private var scanError: String?

    func body(content: Content) -> some View {
        if scope == nil { actions(content) } else { content }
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
            if let progressMessage {
                VStack(spacing: 4) {
                    MascotLoader(height: 120)
                    Text(progressMessage).appFont(.headline)
                }
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
            }
        }
        .toolbar {
            if isInPlace {
            } else if let findRecipes {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Menu { addItems } label: { Label("Add Recipe", systemImage: "square.and.pencil") }
                        Button("Find Recipes for \(findRecipes.title)", systemImage: "sparkle.magnifyingglass", action: findRecipes.perform)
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
                onReview: { result in
                    var result = result
                    if let sample {
                        result.recipe.title = sample.recipe.name
                        if sample.recipe.photo != nil, let photo = sample.photo { result.imageData = photo }
                    }
                    draft = ScanDraft(
                        recipe: library.filed(result.recipe), text: result.sourceText, textTitle: result.sourceTitle,
                        notice: result.message, imageData: result.imageData, stepImages: result.stepImageData
                    )
                }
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
                    scan { try RecipeScanner.recognizeText(in: images) }
                },
                onCancel: { showingScanner = false }
            )
            .ignoresSafeArea()
        }
        #endif
        .fileImporter(isPresented: $showingFileImporter, allowedContentTypes: [.image, .pdf]) { result in
            guard case .success(let url) = result else { return }
            scan {
                let accessing = url.startAccessingSecurityScopedResource()
                defer { if accessing { url.stopAccessingSecurityScopedResource() } }
                return try RecipeScanner.recognizeText(in: try RecipeScanner.images(from: url))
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

    private func scan(_ recognize: @escaping @Sendable () throws -> String) {
        progressMessage = "Reading recipe…"
        Task {
            let result = await Task.detached { Result { try recognize() } }.value
            progressMessage = nil
            switch result {
            case .success(let text):
                let recipe = RecipeTextParser.parse(text)
                if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    scanError = "No text found."
                } else {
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

extension View {
    /// Inside Discover a row can only be added to your recipes; otherwise it swipes, drags and files like any of yours.
    @ViewBuilder
    func libraryRowActions(for recipe: Recipe, removingTagFrom category: String?, readOnly: Bool) -> some View {
        if readOnly {
            self
        } else {
            recipeSwipeActions(for: recipe, removingTagFrom: category).draggable(RecipeDragItem(id: recipe.id))
        }
    }

    @ViewBuilder
    func recipeDrag(_ recipe: Recipe, enabled: Bool) -> some View {
        if enabled { draggable(RecipeDragItem(id: recipe.id)) } else { self }
    }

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
    case discoverSources
    case discover(UUID, DiscoverRoute)
    /// A tag's own home page.
    case tag(String)
    /// Every recipe, from the home's View All.
    case allRecipes
    case feeds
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
    @Environment(\.discover) private var scope
    let node: CategoryNode
    var raised = true

    var body: some View {
        NavigationLink(value: RecipesRoute.opening(.category(node.path), in: scope)) {
            LabeledContent {
                Text("\(RecipeCollection.category(node.path).filter(library.recipes).count)").foregroundStyle(.secondary).monospacedDigit()
            } label: {
                Label(node.name, systemImage: node.children.isEmpty ? "tag" : "folder")
            }
        }
        // The row background only reaches the list from the outermost modifier.
        .categoryDragAndDrop(scope == nil ? node.path : nil)
        .themedRow(raised: raised)
    }
}

/// A collection, category or Discover to open, as a tile.
struct FolderTile: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.discover) private var scope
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
        .categoryDragAndDrop(scope == nil ? categoryPath : nil, axis: .horizontal)
    }
}

extension FolderTile {
    init(collection: RecipeCollection, symbol: String? = nil, recipes: [Recipe], scope: DiscoverScope?) {
        let count = collection.filter(recipes).count
        route = .opening(collection, in: scope)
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
    @Environment(\.discover) private var scope
    let recipe: Recipe
    /// Set over a photo or on paper, where every mark takes the one color that reads there.
    var label: Color?

    var body: some View {
        line
            .appFont(.subheadline, weight: label == nil ? nil : .medium)
            .foregroundStyle(label.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
            .lineLimit(1)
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
        if recipe.isIdea, scope == nil { facts.append(Text("Idea")) }
        if shown.contains(.tags), !recipe.tags.isEmpty {
            facts.append(Text(recipe.tags.map { CategoryTree.components($0).last ?? $0 }.joined(separator: ", ")))
        }
        if shown.contains(.time), let minutes = recipe.totalMinutes { facts.append(Text("\(minutes) min")) }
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
    }
}
