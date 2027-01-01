import RecipeKit
import SwiftUI

/// A shelf: a band of its paper with its name and food, and a page over it with its sections and recipes.
/// A nested tag opens its shelf on that section.
struct ShelfPage: View {
    @EnvironmentObject private var library: RecipeLibrary
    #if os(macOS)
    @EnvironmentObject private var router: AppRouter
    #else
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    @Environment(HomeBrowsing.self) private var browsing: HomeBrowsing?
    @Environment(\.discover) private var scope
    @Environment(\.appearance) private var appearance
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage(AppSettings.Key.homeSort) private var savedSort = RecipeSort.recent
    @AppStorage(AppSettings.Key.defaultSort) private var defaultSort = RecipeSort.recent
    @AppStorage(AppSettings.Key.remembersSort) private var remembersSort = true
    @AppStorage(AppSettings.Key.quickChips) private var quickChipsRaw = QuickChip.raw(QuickChip.defaults)
    @StoredTagKinds private var kinds
    @Binding var selection: Recipe.ID?
    @State private var shelf: String
    /// The shelf itself, or one of its sections at any depth.
    @State private var section: String
    @State private var titleInBar = false
    @State private var editing: Recipe?
    @State private var scanning = false
    @State private var renaming = false
    @State private var newName = ""
    /// The tag that already has the new name, while asking whether to combine the two.
    @State private var joining: String?

    init(path: String, selection: Binding<Recipe.ID?>) {
        _selection = selection
        _shelf = State(initialValue: CategoryTree.components(path).first ?? path)
        _section = State(initialValue: CategoryTree.normalized(path))
    }

    private var isShort: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }

    private var isBeside: Bool { isShort && !typeSize.isAccessibilitySize }

    private var isRegular: Bool {
        #if os(iOS)
        sizeClass == .regular
        #else
        true
        #endif
    }

    private var margin: CGFloat { isRegular ? 28 : 20 }
    private var name: String { CategoryTree.node(at: shelf, in: library.categoryTree)?.name ?? shelf }
    private var style: ShelfStyle { ShelfStyle.of(shelf, in: library, kinds: kinds) }
    private var canvas: AnyShapeStyle { appearance.canvas.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.background) }
    private var sort: RecipeSort { remembersSort ? savedSort : browsing?.chosenSort ?? defaultSort }

    private var recipes: [Recipe] {
        sort.sorted(RecipeCollection.category(section).filter(library.recipes), seed: browsing?.shuffleSeed ?? 0)
    }

    private func turn(_ change: () -> Void) { withAnimation(reduceMotion ? Motion.reduced : Motion.turn, change) }

    var body: some View {
        Group {
            if library.recipes.isEmpty, let scope {
                DiscoverStatusView(catalog: scope.catalog)
            } else if library.recipes.isEmpty {
                EmptyLibraryView()
            } else {
                GeometryReader { space in
                    if isBeside { sideBySide(space) } else { stacked(space) }
                }
            }
        }
        .themedCanvas()
        .navigationTitle(titleInBar ? name : "")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .recipeActions(selection: $selection, findRecipes: scope == nil && !library.recipes.isEmpty
            ? FindRecipesAction(title: sectionName, more: AnyView(shelfMenu)) { scanning = true } : nil)
        .toolbar {
            if scope != nil { ToolbarItem(placement: .primaryAction) { Menu { sortMenu } label: { Label("More", systemImage: "ellipsis") } } }
        }
        .sensoryFeedback(.selection, trigger: section)
        .panel(item: $editing) { recipe in
            RecipeEditorView(recipe: recipe) { saved, image, steps in Task { await library.save(saved, image: image, steps: steps) } }
        }
        .panel(isPresented: $scanning) {
            CategoryScanSheet(category: section, candidates: RecipeTags.recipes(fitting: section, among: library.recipes))
        }
        .alert(section == shelf ? "Rename Shelf" : "Rename Section", isPresented: $renaming) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Rename", action: rename).disabled(CategoryTree.normalized(newName).isEmpty)
        } message: {
            Text("Every recipe in \(sectionName) moves with it.")
        }
        .alert("You already have \(joining.map(CategoryTree.displayName) ?? "")", isPresented: Binding(get: { joining != nil }, set: { if !$0 { joining = nil } }), presenting: joining) { destination in
            Button("Cancel", role: .cancel) {}
            Button("Combine") { rename(to: destination, joins: true) }
        } message: { _ in
            Text("Every recipe in \(sectionName) moves there, and \(sectionName) goes away.")
        }
    }

    // MARK: Layouts

    /// The band scrolls with the page lying over its foot, and its paper carries on above it for a pull down.
    private func stacked(_ space: GeometryProxy) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                title
                    .padding(.top, space.safeAreaInsets.top + 8)
                    .frame(maxWidth: .infinity, minHeight: max(isRegular ? 236 : 268, space.safeAreaInsets.top + 120), alignment: .bottomLeading)
                    .padding(.bottom, Radius.page)
                    .background(alignment: .bottomTrailing) {
                        FoodArt(style.food, size: 206)
                            .lands()
                            .offset(x: isRegular ? -84 : 36, y: -Radius.page + 20)
                            .accessibilityHidden(true)
                    }
                    .background(alignment: .bottom) { Rectangle().fill(style.paper.fill).frame(height: 2000) }
                    .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).maxY < space.safeAreaInsets.top + Radius.page } action: { passed in
                        withAnimation(.easeInOut(duration: 0.2)) { titleInBar = passed }
                    }
                VStack(alignment: .leading, spacing: 20) {
                    sectionRows
                    if isRegular, !typeSize.isAccessibilitySize { cards(minimum: 260) } else { rows }
                }
                .padding(.top, 24)
                .padding(.bottom, KitchenSpace.section)
                .frame(maxWidth: .infinity, minHeight: max(space.size.height - 100, 0), alignment: .top)
                .background { pageTop }
                .padding(.top, -Radius.page)
            }
        }
        .ignoresSafeArea(edges: .top)
        .swipeActionsOutsideLists()
        .scrollEdgeEffectHidden(!titleInBar, for: .top)
        .modifier(BarColor(scheme: titleInBar ? nil : style.paper.isDark ? .dark : .light))
    }

    /// A phone on its side has no height to give a band, so the color stands beside the page.
    private func sideBySide(_ space: GeometryProxy) -> some View {
        let inset = space.safeAreaInsets
        return HStack(spacing: -Radius.page) {
            title
                .padding(.bottom, inset.bottom + (scope == nil ? 44 : 0))
                .padding(.leading, inset.leading)
                .padding(.trailing, Radius.page)
                .frame(maxHeight: .infinity, alignment: .bottomLeading)
                .frame(width: inset.leading + 236, alignment: .leading)
                .background(alignment: .topTrailing) {
                    FoodArt(style.food, size: 148).lands().offset(x: -Radius.page + 4, y: 52).accessibilityHidden(true)
                }
                .background { Rectangle().fill(style.paper.fill) }
            ScrollView {
                VStack(alignment: .leading, spacing: KitchenSpace.heading) {
                    sectionRows
                    cards(minimum: 240)
                }
                .padding(.top, inset.top + 12)
                .padding(.bottom, inset.bottom + 12)
                .padding(.trailing, inset.trailing)
            }
            .swipeActionsOutsideLists()
            .background(canvas)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: Radius.page, bottomLeadingRadius: Radius.page, style: .continuous))
        }
        .ignoresSafeArea()
        .scrollEdgeEffectHidden(true, for: .top)
        .modifier(BarColor(scheme: style.paper.isDark ? nil : .light))
    }

    private var pageTop: some View {
        UnevenRoundedRectangle(topLeadingRadius: Radius.page, topTrailingRadius: Radius.page, style: .continuous)
            .fill(canvas)
            .overlay(alignment: .top) { PageEdge() }
    }

    // MARK: Pieces

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .displayTitle()
                .lineLimit(isShort || typeSize.isAccessibilitySize ? 3 : 2)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(RecipesHomeView.countText(RecipeCollection.category(shelf).filter(library.recipes).count)).appFont(.subheadline)
        }
        .foregroundStyle(style.paper.label)
        .padding(.horizontal, margin)
        .padding(.bottom, 20)
        .frame(maxWidth: isShort ? .infinity : 460, alignment: .leading)
        .padding(.trailing, isShort || typeSize.isAccessibilitySize ? 0 : 132)
        .shelfRootDrop(scope == nil)
    }

    /// A row of sections, and one more for each section picked that has its own. Beside the band they wrap, having no full width to scroll across.
    @ViewBuilder
    private var sectionRows: some View {
        let rows = levels
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                ForEach(rows, id: \.path) { parent in
                    if isBeside {
                        ChipFlow { chips(parent) }.padding(.horizontal, margin)
                    } else {
                        ScrollView(.horizontal, showsIndicators: false) { HStack(spacing: 8) { chips(parent) } }
                            .contentMargins(.horizontal, margin, for: .scrollContent)
                            .scrollClipDisabled()
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func chips(_ parent: CategoryNode) -> some View {
        chip("All", path: parent.path, isOn: section.caseInsensitiveCompare(parent.path) == .orderedSame)
            .accessibilityLabel("All of \(parent.name)")
        ForEach(parent.children) { node in
            chip(node.name, path: node.path, isOn: CategoryTree.tag(section, isIn: node.path))
                .categoryDragAndDrop(scope == nil ? node.path : nil, axis: .horizontal, cornerRadius: 18)
                .contextMenu {
                    if scope == nil {
                        Button("Make It a Shelf", systemImage: "square.grid.2x2") {
                            turn { section = shelf }
                            $kinds.keepShelf(node.path, movedTo: nil)
                            Task { await library.moveCategory(node.path, toParent: nil, before: nil) }
                        }
                    }
                }
        }
    }

    private var levels: [CategoryNode] {
        var found: [CategoryNode] = []
        var next = CategoryTree.node(at: shelf, in: library.categoryTree)
        while let node = next, !node.children.isEmpty {
            found.append(node)
            next = node.children.first { CategoryTree.tag(section, isIn: $0.path) }
        }
        return found
    }

    private func chip(_ title: String, path: String, isOn: Bool) -> some View {
        Button { turn { section = path } } label: { Text(title).shelfChip(isOn: isOn) }
            .buttonStyle(.plain)
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    @ViewBuilder
    private var rows: some View {
        let recipes = recipes
        if recipes.isEmpty { empty } else {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(recipes) { recipe in
                    VStack(spacing: 0) {
                        if recipe.id != recipes.first?.id { Divider().padding(.horizontal, margin) }
                        Button { selection = recipe.id } label: {
                            RecipeRow(recipe: recipe).padding(.horizontal, margin).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                        }
                        .environment(\.recipeNotes, notes(recipe))
                        .buttonStyle(.plain)
                        .contextMenu { recipeMenu(recipe) }
                    }
                    .libraryRowActions(for: recipe, removingTagFrom: section, readOnly: scope != nil)
                }
            }
            .animation(reduceMotion ? Motion.reduced : Motion.turn, value: recipes.map(\.id))
        }
    }

    @ViewBuilder
    private func cards(minimum: CGFloat) -> some View {
        let recipes = recipes
        if recipes.isEmpty { empty } else {
            GridSection(title: nil, minimum: minimum, spacing: isShort ? 16 : 20) {
                ForEach(recipes) { recipe in
                    Button { selection = recipe.id } label: {
                        if isShort { RecipeRow(recipe: recipe) } else { RecipeCard(recipe: recipe) }
                    }
                    .environment(\.recipeNotes, notes(recipe))
                    .buttonStyle(.plain)
                    .recipeDrag(recipe, enabled: scope == nil)
                    .contextMenu { recipeMenu(recipe) }
                }
            }
            .padding(.horizontal, margin)
            .animation(reduceMotion ? Motion.reduced : Motion.turn, value: recipes.map(\.id))
        }
    }

    private var empty: some View {
        EmptyStateView(symbol: "tray", title: "No recipes here yet", message: "File a recipe in \(sectionName) from its page.")
            .frame(maxWidth: .infinity)
    }

    private func notes(_ recipe: Recipe) -> [String] {
        [recipe.totalMinutes.map(RecipeDetailView.duration), HomeFilter.shelfNote(recipe, in: .category(section), shelves: [])].compactMap { $0 }
    }

    private var sectionName: String { CategoryTree.components(section).last ?? name }

    // MARK: Menus

    @ViewBuilder
    private func recipeMenu(_ recipe: Recipe) -> some View {
        if let scope {
            DiscoverAddButton(catalog: scope.catalog, scope: scope, id: recipe.id)
        } else {
            RecipeQuickActions(recipe: recipe)
            Button("Edit", systemImage: "pencil") {
                #if os(macOS)
                router.editRecipeID = recipe.id
                selection = recipe.id
                #else
                editing = recipe
                #endif
            }
            Button("Take Off \(sectionName)", systemImage: "tag.slash") { Task { await library.removeTags(recipe, in: section) } }
        }
    }

    @ViewBuilder
    private var shelfMenu: some View {
        Divider()
        sortMenu
        Button("Rename \(sectionName)…", systemImage: "pencil") {
            newName = sectionName
            renaming = true
        }
        if let node = CategoryTree.node(at: shelf, in: library.categoryTree), node.children.isEmpty {
            let isFact = kinds.isFact(node)
            Button(isFact ? "Show as Shelf" : "Show as Fact", systemImage: isFact ? "square.grid.2x2" : "text.magnifyingglass") {
                $kinds.show(node.name, asFact: !isFact)
            }
        }
    }

    private var sortMenu: some View {
        Menu {
            Picker("Sort By", selection: Binding(get: { sort }, set: choose)) {
                ForEach(RecipeSort.allCases, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            if sort == .shuffle { Button("Shuffle Again", systemImage: "arrow.trianglehead.2.clockwise") { choose(.shuffle) } }
        } label: {
            Label("Sort By", systemImage: "arrow.up.arrow.down")
            Text(sort.title)
        }
    }

    private func choose(_ sort: RecipeSort) {
        if sort == .shuffle { browsing?.shuffleSeed = .random(in: .min ... .max) }
        if remembersSort { savedSort = sort } else { browsing?.chosenSort = sort }
    }

    private func rename() {
        let tree = library.categoryTree
        guard let destination = CategoryTree.destination(renaming: section, to: newName, in: tree) else { return }
        let isRecased = destination.caseInsensitiveCompare(section) == .orderedSame
        if !isRecased, CategoryTree.node(at: destination, in: tree) != nil { joining = destination } else { rename(to: destination, joins: false) }
    }

    private func rename(to new: String, joins: Bool) {
        let old = section, oldName = sectionName, oldChips = quickChipsRaw, oldKinds = kinds
        let node = CategoryTree.node(at: old, in: library.categoryTree)
        Task {
            guard let undo = await library.renameCategory(old, to: new) else { return }
            let newChips = QuickChip.renaming(old, to: new, in: oldChips)
            if newChips != oldChips { quickChipsRaw = newChips }
            if !joins, let node, CategoryTree.parent(of: old) == nil, CategoryTree.parent(of: new) == nil { kinds.rename(node, to: new) }
            browsing?.filter.rename(old, to: new)
            browsing?.browseFilter.rename(old, to: new)
            show(new)
            let newName = CategoryTree.displayName(new), newKinds = kinds
            ToastCenter.shared.show(joins ? "“\(oldName)” is now part of “\(newName)”" : "“\(oldName)” is now “\(newName)”") {
                await undo()
                if quickChipsRaw == newChips { quickChipsRaw = oldChips }
                if kinds == newKinds { kinds = oldKinds }
                show(old)
            }
        }
    }

    private func show(_ path: String) {
        shelf = CategoryTree.components(path).first ?? path
        section = path
    }
}

private extension View {
    /// A section dropped on the shelf's name comes off it and becomes a shelf.
    @ViewBuilder
    func shelfRootDrop(_ isOn: Bool) -> some View {
        if isOn { categoryRootDrop() } else { self }
    }
}
