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
    @Environment(\.appearance) private var appearance
    @Environment(\.appAccent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.referenceDate) private var fixedNow
    @AppStorage(AppSettings.Key.shelfSort) private var sort = ShelfSort.newest
    /// Nil until someone picks: cards where there's room, rows on a phone.
    @AppStorage(AppSettings.Key.shelfCards) private var chosenCards: Bool?
    @AppStorage(AppSettings.Key.recentlyViewed) private var openedRaw = ""
    @AppStorage(AppSettings.Key.declinedForShelves) private var declined = DeclinedForShelves()
    @AppStorage(AppSettings.Key.shelfPicks) private var picks = ShelfPicks()
    @AppStorage(AppSettings.Key.quickChips) private var quickChipsRaw = QuickChip.raw(QuickChip.defaults)
    @StoredTagKinds private var kinds
    /// The food hangs past the edge of a phone, and the title keeps clear of what's left.
    private static let foodSize: CGFloat = 176
    private static let foodBleed: CGFloat = 36

    @Binding var selection: Recipe.ID?
    @State private var shelf: String
    /// The shelf itself, or one of its sections at any depth.
    @State private var section: String
    @State private var titleInBar = false
    @State private var bandHeight = CGFloat.infinity
    /// Read when the page comes up, so rows don't move under a recipe as it opens.
    @State private var opened: RecentlyOpened?
    @State private var offered: [Recipe] = []
    /// Once someone has sorted, switched or jumped, what comes into view arrives together in place of one after another.
    @State private var arranged = false
    @State private var seed = Int.random(in: .min ... .max)
    @State private var editing: Recipe?
    @State private var scanning = false
    @State private var editingGroups = false
    @State private var pick: Recipe.ID?
    @AccessibilityFocusState private var focus: ShelfPick.Spot?
    @State private var candidates: [Recipe] = []
    @State private var renaming = false
    @State private var newName = ""
    /// The tag that already has the new name, while asking whether to combine the two.
    @State private var joining: String?

    init(path: String, selection: Binding<Recipe.ID?>, pick: Recipe.ID? = nil) {
        _selection = selection
        _shelf = State(initialValue: CategoryTree.components(path).first ?? path)
        _section = State(initialValue: CategoryTree.normalized(path))
        _pick = State(initialValue: pick)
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
    private var shelfCount: Int { RecipeCollection.category(shelf).filter(library.recipes).count }
    private var name: String { CategoryTree.node(at: shelf, in: library.categoryTree)?.name ?? shelf }
    private var style: ShelfStyle { ShelfStyle.of(shelf, in: library, kinds: kinds) }
    private var canvas: AnyShapeStyle { appearance.canvas.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.background) }
    private var now: Date { fixedNow ?? Date() }
    private var viewed: RecentlyOpened { opened ?? RecentlyOpened(rawValue: openedRaw) }
    private var showsCards: Bool { !typeSize.isAccessibilitySize && (chosenCards ?? (isRegular && !isShort)) }
    /// Rows sit in columns wherever a page is wider than a phone held upright.
    private var hasColumns: Bool { showsCards || ((isRegular || isShort) && !typeSize.isAccessibilitySize) }

    private var sections: [ShelfSection] {
        let sorted = sort.sections(RecipeCollection.category(section).filter(library.recipes), opened: viewed, seed: seed, now: now)
        guard sort.isGrouped else { return sorted }
        let grouped = ShelfSection.groups(sorted.flatMap(\.recipes), under: library.groups(on: shelf, kinds: kinds), rest: "Everything else")
        return grouped.count > 1 ? grouped : sorted
    }

    /// A page of its own on a phone. Anywhere wider its rows would stretch right across, so it opens like the app's other editors.
    private func editingGroups(beside: Bool) -> Binding<Bool> {
        Binding { editingGroups && isRegular == beside } set: { if isRegular == beside { editingGroups = $0 } }
    }

    private func turn(_ change: () -> Void) { withAnimation(reduceMotion ? Motion.reduced : Motion.turn, change) }

    var body: some View {
        Group {
            if library.recipes.isEmpty {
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
        .recipeActions(selection: $selection, findRecipes: !library.recipes.isEmpty
            ? FindRecipesAction(title: sectionName, more: AnyView(shelfMenu)) { scan(RecipeTags.recipes(fitting: section, among: library.recipes)) } : nil)
        .onAppear { opened = RecentlyOpened(rawValue: openedRaw) }
        .onChange(of: isBeside) { titleInBar = false }
        .task(id: OfferKey(recipes: library.recipes, section: section, declined: declined[section])) {
            let recipes = library.recipes, section = section, declined = declined[section]
            let found = await Task.detached { RecipeTags.belonging(on: section, among: recipes, except: declined) }.value
            guard !Task.isCancelled, found != offered else { return }
            turn { offered = found }
        }
        .haptic(.tick, trigger: section)
        .navigationDestination(isPresented: editingGroups(beside: false)) { EditGroupsPage(shelf: shelf) }
        .panel(isPresented: editingGroups(beside: true)) {
            NavigationStack {
                EditGroupsPage(shelf: shelf)
                    .toolbar { ToolbarItem(placement: .confirmationAction) { ConfirmButton { editingGroups = false } } }
            }
            .tint(accent)
        }
        .panel(item: $editing) { recipe in
            RecipeEditorView(recipe: recipe) { saved, image, steps in Task { await library.save(saved, image: image, steps: steps) } }
        }
        .panel(isPresented: $scanning) {
            CategoryScanSheet(category: section, candidates: candidates)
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
        let sections = sections, band = max(isRegular ? 236 : 268, space.safeAreaInsets.top + 120)
        return lettered(sections, space: space, top: (bandHeight.isFinite && !(arrangement == .tall && picked != nil) ? bandHeight - Radius.page : band) - space.safeAreaInsets.top + controlsHeight, bottom: isRegular ? 20 : 72) { ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                    .padding(.top, space.safeAreaInsets.top + 8)
                    .frame(maxWidth: .infinity, minHeight: band, alignment: .bottomLeading)
                    .padding(.bottom, Radius.page)
                    .background(alignment: .bottomTrailing) {
                        FoodArt(style.food, size: isRegular ? 206 : Self.foodSize)
                            .lands()
                            .opacity(picked == nil || isRegular && !typeSize.isAccessibilitySize && space.size.width > 940 ? 1 : 0)
                            .offset(x: isRegular ? -84 : Self.foodBleed, y: -Radius.page + (isRegular ? 20 : 4))
                            .accessibilityHidden(true)
                    }
                    .background(alignment: .bottom) { Rectangle().fill(style.paper.fill).frame(height: 2000) }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bandHeight = $0 }
                VStack(alignment: .leading, spacing: 20) {
                    controls
                    content(sections, width: space.size.width)
                }
                .padding(.top, 24)
                .padding(.bottom, KitchenSpace.section)
                .frame(maxWidth: .infinity, minHeight: max(space.size.height - 100, 0), alignment: .top)
                .background { pageTop }
                .padding(.top, -Radius.page)
            }
        }
        .ignoresSafeArea(edges: .top)
        // Read from the scroll view: a jump by letter can pass the band without it reporting a new place.
        .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top > bandHeight - Radius.page - space.safeAreaInsets.top } action: { _, passed in
            withAnimation(.easeInOut(duration: 0.2)) { titleInBar = passed }
        }
        .swipeActionsOutsideLists() }
        .scrollEdgeEffectHidden(!titleInBar, for: .top)
        .modifier(BarColor(scheme: titleInBar ? nil : style.paper.isDark ? .dark : .light))
    }

    /// A phone on its side has no height to give a band, so the color stands beside the page.
    private func sideBySide(_ space: GeometryProxy) -> some View {
        let inset = space.safeAreaInsets, sections = sections
        return HStack(spacing: -Radius.page) {
            header
                .padding(.top, picked == nil ? 0 : inset.top)
                .padding(.bottom, picked == nil ? inset.bottom + (canPick ? 4 : 44) : 4)
                .padding(.leading, inset.leading)
                .padding(.trailing, Radius.page)
                .frame(maxHeight: .infinity, alignment: .bottomLeading)
                .frame(width: inset.leading + 236, alignment: .leading)
                .background(alignment: .topTrailing) {
                    FoodArt(style.food, size: 148).lands().opacity(picked == nil ? 1 : 0).offset(x: -Radius.page + 4, y: 52).accessibilityHidden(true)
                }
                .background { Rectangle().fill(style.paper.fill) }
            lettered(sections, space: space, top: inset.top + 12 + controlsHeight, bottom: inset.bottom + 8, trailing: inset.trailing) { ScrollView {
                VStack(alignment: .leading, spacing: KitchenSpace.heading) {
                    controls
                    content(sections, width: 0)
                }
                .padding(.top, inset.top + 12)
                .padding(.bottom, inset.bottom + 12)
                .padding(.trailing, inset.trailing)
            }
            .swipeActionsOutsideLists() }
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

    /// An idea has nothing to cook from yet.
    private func cookable(in path: String) -> LazyFilterSequence<[Recipe]> {
        library.recipes.lazy.filter { !$0.isIdea && $0.tags.contains { CategoryTree.tag($0, isIn: path) } }
    }
    private var canPick: Bool { cookable(in: shelf).prefix(ShelfPicks.fewestRecipes).count == ShelfPicks.fewestRecipes }
    private var picked: Recipe? {
        library.recipe(id: pick).flatMap { $0.tags.contains { CategoryTree.tag($0, isIn: shelf) } ? $0 : nil }
    }
    private var arrangement: ShelfPick.Arrangement { isBeside ? .beside : isRegular && !typeSize.isAccessibilitySize ? .wide : .tall }

    private var header: some View {
        // One container, so swapping what it holds leaves the band behind it alone.
        ZStack(alignment: .bottomLeading) {
            if let picked {
                ShelfPick(recipe: picked, note: (viewed.dates[picked.id] == nil ? ShelfSort.newest : .lastViewed).note(for: picked, section: nil, opened: viewed, now: now), style: style,
                          arrangement: arrangement, focus: $focus,
                          open: { selection = picked.id }, another: dealOne, close: putBack)
                    .padding(.horizontal, margin)
                    .padding(.bottom, 20)
                    .transition(.opacity)
            } else {
                title.transition(.opacity)
            }
        }
    }

    private func dealOne() {
        var random = SystemRandomNumberGenerator()
        // The section being looked at, unless it leaves nothing to choose between.
        let inSection = Array(cookable(in: section)), isChoice = inSection.count > 1
        let all = isChoice ? inSection : Array(cookable(in: shelf)), today = DayKey.string(from: now)
        let planned = Set(library.mealPlan.filter { $0.day >= today }.compactMap(\.recipeID)), free = all.filter { !planned.contains($0.id) }
        guard let next = picks.next(on: isChoice ? section : shelf, from: free.contains { $0.id != pick } ? free : all, opened: RecentlyOpened(rawValue: openedRaw), now: now, current: pick, using: &random) else { return }
        let isFirst = picked == nil
        Haptic.drop.play()
        withAnimation(reduceMotion ? Motion.reduced : Motion.place) { pick = next }
        if isFirst { moveFocus(to: .dish) } else if let title = library.recipe(id: next)?.title { AccessibilityNotification.Announcement(title).post() }
    }

    private func putBack() {
        turn { pick = nil }
        moveFocus(to: .button)
    }

    /// What takes the focus isn't on the page until the change has drawn.
    private func moveFocus(to spot: ShelfPick.Spot) {
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            focus = spot
        }
    }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(name)
                .displayTitle()
                .lineLimit(isShort || typeSize.isAccessibilitySize ? 3 : 2)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Text(RecipesHomeView.countText(shelfCount)).appFont(.subheadline)
            if canPick { ShelfPickButton(paper: style.paper, action: dealOne).accessibilityFocused($focus, equals: .button).padding(.top, 10) }
        }
        .foregroundStyle(style.paper.label)
        .rises(once: "shelf.title.\(shelf)")
        .padding(.horizontal, margin)
        .padding(.bottom, 20)
        .frame(maxWidth: isShort ? .infinity : 460, alignment: .leading)
        .padding(.trailing, isShort || typeSize.isAccessibilitySize ? 0 : isRegular ? 132 : Self.foodSize - Self.foodBleed - margin + 12)
        .categoryRootDrop()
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
            .rises(once: "shelf.sections.\(shelf)")
        }
    }

    @ViewBuilder
    private func chips(_ parent: CategoryNode) -> some View {
        chip("All", path: parent.path, isOn: section.caseInsensitiveCompare(parent.path) == .orderedSame)
            .accessibilityLabel("All of \(parent.name)")
        ForEach(parent.children) { node in
            chip(node.name, path: node.path, isOn: CategoryTree.tag(section, isIn: node.path))
                .categoryDragAndDrop(node.path, axis: .horizontal, cornerRadius: 18)
                .contextMenu {
                    Button("Make It a Shelf", systemImage: "square.grid.2x2") {
                        turn { section = shelf }
                        $kinds.keepShelf(node.path, movedTo: nil)
                        Task { await library.moveCategory(node.path, toParent: nil, before: nil) }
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
    private var controls: some View {
        if shelfCount > 1 {
            ShelfBar(sort: sort, showsCards: Binding(get: { showsCards }, set: { arranged = true; chosenCards = $0 }), paper: style.paper, choose: choose)
                .padding(.horizontal, margin)
                .rises(once: "shelf.bar.\(shelf)")
        }
        sectionRows
    }

    /// From the top of the page to its first recipe, which is where the letters begin.
    private var controlsHeight: CGFloat { 24 + 44 + 20 + CGFloat(levels.count) * 56 }

    /// Puts the letters beside a list in name order, once it's long enough to need them.
    private func lettered(_ sections: [ShelfSection], space: GeometryProxy, top: @autoclosure @escaping () -> CGFloat, bottom: CGFloat, trailing: CGFloat = 0, @ViewBuilder list: () -> some View) -> some View {
        let page = list()
        return ScrollViewReader { reader in
            page.overlay(alignment: .trailing) {
                // A tall card leaves the letters no room until it has scrolled away.
                if picked == nil || arrangement != .tall || titleInBar, sort == .name, sections.count > 4, sections.reduce(0, { $0 + $1.recipes.count }) > 12 {
                    LetterStrip(letters: sections.compactMap(\.title), paper: style.paper) { letter in
                        guard let found = sections.first(where: { $0.title == letter }), let first = found.recipes.first else { return }
                        arranged = true
                        // An anchor lines up the same fraction of the item and the screen, so the item's own height counts.
                        let height: CGFloat = !hasColumns ? 48 : !showsCards ? 88 : isRegular ? 230 : 260
                        let anchor = UnitPoint(x: 0.5, y: (space.safeAreaInsets.top + 8) / max(space.size.height + space.safeAreaInsets.top - height, 1))
                        if hasColumns { reader.scrollTo(first.id, anchor: anchor) } else { reader.scrollTo(found.id, anchor: anchor) }
                    }
                    .rises(once: "shelf.letters.\(shelf)")
                    .padding(.top, top())
                    .padding(.bottom, bottom)
                    .padding(.trailing, trailing)
                    .transition(.opacity)
                }
            }
        }
    }

    @ViewBuilder
    private func content(_ sections: [ShelfSection], width: CGFloat) -> some View {
        Group {
            if sections.isEmpty { empty } else if hasColumns { columns(sections) } else { rows(sections) }
        }
        .animation(reduceMotion ? Motion.reduced : Motion.turn, value: sections.map { $0.recipes.map(\.id) })
        .transaction { if arranged, !reduceMotion, $0.animation != nil { $0.animation = Motion.turn } }
        if !offered.isEmpty {
            ShelfOffer(recipes: offered, name: sectionName, paper: style.paper, isWide: isRegular && width >= 900, open: { selection = $0.id }, add: add, decline: decline) { scan(offered) }
                .padding(.horizontal, margin)
                .padding(.top, 4)
                .rises(once: "shelf.offer.\(section)")
                .transition(.opacity)
        }
    }

    private func rows(_ sections: [ShelfSection]) -> some View {
        let editable = editable(sections)
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(sections) { group in
                heading(group, edits: group.id == editable).id(group.id)
                ForEach(group.recipes) { recipe in
                    VStack(spacing: 0) {
                        Divider().padding(.horizontal, margin).opacity(recipe.id == group.recipes.first?.id ? 0 : 1)
                        button(recipe) { RecipeRow(recipe: recipe).padding(.horizontal, margin).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle()) }
                    }
                    .recipeSwipeActions(for: recipe, removingTagFrom: section)
                    .draggable(RecipeDragItem(id: recipe.id))
                    // A row kept from another order would hold on to its old divider.
                    .id("\(group.id).\(recipe.id)")
                }
            }
        }
    }

    /// Letters are left off here: most hold a recipe or two, and each would leave a row of columns mostly empty.
    private func columns(_ sections: [ShelfSection]) -> some View {
        let groups = sort == .name ? [ShelfSection(id: "names", recipes: sections.flatMap(\.recipes))] : sections
        let isPhoneCard = showsCards && !isRegular, editable = editable(sections)
        return LazyVStack(alignment: .leading, spacing: 0) {
            ForEach(groups) { group in
                heading(group, edits: group.id == editable)
                GridSection(title: nil, minimum: isPhoneCard ? 150 : showsCards ? 260 : isShort ? 240 : 300, spacing: isPhoneCard || isShort ? 16 : 20) {
                    ForEach(group.recipes) { recipe in
                        button(recipe) {
                            if isPhoneCard { ShelfPicture(recipe: recipe) } else if showsCards { RecipeCard(recipe: recipe) } else { RecipeRow(recipe: recipe) }
                        }
                        .draggable(RecipeDragItem(id: recipe.id))
                    }
                }
                .padding(.horizontal, margin)
                .padding(.bottom, 12)
            }
        }
    }

    /// The first group's heading has the way to change them all.
    private func editable(_ sections: [ShelfSection]) -> String? {
        sections.first.flatMap { $0.id.hasPrefix("group-") ? $0.id : nil }
    }

    @ViewBuilder
    private func heading(_ group: ShelfSection, edits: Bool) -> some View {
        if let title = group.title {
            let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
            layout {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title).appFont(.title3, weight: .bold)
                    Text("\(group.recipes.count)").appFont(.subheadline).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(title), \(RecipesHomeView.countText(group.recipes.count))")
                .accessibilityAddTraits(.isHeader)
                if edits {
                    if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
                    Button("Edit Groups") { editingGroups = true }
                        .appFont(.subheadline, weight: .semibold)
                        .buttonStyle(.plain)
                        .foregroundStyle(.tint)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle().inset(by: -6))
                }
            }
            .padding(.horizontal, margin)
            .padding(.top, 12)
            .padding(.bottom, hasColumns ? 12 : 4)
            .rises(once: "shelf.heading.\(shelf).\(group.id)")
        }
    }

    private func button(_ recipe: Recipe, @ViewBuilder label: () -> some View) -> some View {
        Button { selection = recipe.id } label: { label() }
            .environment(\.recipeNotes, [sort.note(for: recipe, section: HomeFilter.shelfNote(recipe, in: .category(section), shelves: []), opened: viewed, now: now)])
            .buttonStyle(.plain)
            .contextMenu { recipeMenu(recipe) }
    }

    private var empty: some View {
        EmptyStateView(symbol: "tray", title: "No recipes here yet", message: "File a recipe in \(sectionName) from its page.")
            .frame(maxWidth: .infinity)
            .rises(once: "shelf.empty.\(section)")
    }

    private var sectionName: String { CategoryTree.components(section).last ?? name }

    // MARK: Menus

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
        Button("Take Off \(sectionName)", systemImage: "tag.slash") { Task { await library.removeTags(recipe, in: section) } }
    }

    @ViewBuilder
    private var shelfMenu: some View {
        Divider()
        sortMenu
        if shelfCount > 1 { Button("Edit Groups", systemImage: "rectangle.grid.1x2") { editingGroups = true } }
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
                ForEach(ShelfSort.inMenu, id: \.self) { Label($0.title, systemImage: $0.symbol).tag($0) }
            }
            if sort == .shuffle { Button("Shuffle Again", systemImage: "arrow.trianglehead.2.clockwise") { choose(.shuffle) } }
        } label: {
            Label("More Ways to Sort", systemImage: "arrow.up.arrow.down")
            if ShelfSort.inMenu.contains(sort) { Text(sort.title) }
        }
    }

    private func choose(_ new: ShelfSort) {
        if new == .shuffle { seed = .random(in: .min ... .max) }
        opened = RecentlyOpened(rawValue: openedRaw)
        arranged = true
        turn { sort = new }
    }

    // MARK: Filing what was offered

    private func scan(_ recipes: [Recipe]) {
        candidates = recipes
        scanning = true
    }

    private func add(_ recipes: [Recipe]) {
        let path = section, name = sectionName
        Haptic.drop.play()
        Task {
            for recipe in recipes { await library.addTag(recipe.id, to: path) }
            let filed = recipes.compactMap { library.recipe(id: $0.id) }.filter { recipe in recipe.tags.contains { CategoryTree.tag($0, isIn: path) } }
            guard !filed.isEmpty else { return }
            ToastCenter.shared.show(filed.count == 1 ? "Added to \(name)" : "\(filed.count) added to \(name)") {
                for recipe in filed.compactMap({ library.recipe(id: $0.id) }) { await library.removeTags(recipe, in: path) }
            }
        }
    }

    private func decline(_ recipes: [Recipe]) {
        let path = section, ids = recipes.map(\.id)
        declined.decline(ids, for: path)
        ToastCenter.shared.show(ids.count == 1 ? "Won't suggest it for \(sectionName) again" : "Won't suggest these for \(sectionName) again") {
            declined.restore(ids, for: path)
        }
    }

    private func rename() {
        let tree = library.categoryTree
        guard let destination = CategoryTree.destination(renaming: section, to: newName, in: tree) else { return }
        let isRecased = destination.caseInsensitiveCompare(section) == .orderedSame
        if !isRecased, CategoryTree.node(at: destination, in: tree) != nil { joining = destination } else { rename(to: destination, joins: false) }
    }

    private func rename(to new: String, joins: Bool) {
        let old = section, oldName = sectionName, oldChips = quickChipsRaw, oldKinds = kinds, oldDeclined = declined
        let node = CategoryTree.node(at: old, in: library.categoryTree)
        Task {
            guard let undo = await library.renameCategory(old, to: new) else { return }
            let newChips = QuickChip.renaming(old, to: new, in: oldChips)
            if newChips != oldChips { quickChipsRaw = newChips }
            if !joins, let node, CategoryTree.parent(of: old) == nil, CategoryTree.parent(of: new) == nil { kinds.rename(node, to: new) }
            declined.rename(old, to: new)
            browsing?.filter.rename(old, to: new)
            browsing?.browseFilter.rename(old, to: new)
            show(new)
            let newName = CategoryTree.displayName(new), newKinds = kinds, newDeclined = declined
            ToastCenter.shared.show(joins ? "“\(oldName)” is now part of “\(newName)”" : "“\(oldName)” is now “\(newName)”") {
                await undo()
                if quickChipsRaw == newChips { quickChipsRaw = oldChips }
                if kinds == newKinds { kinds = oldKinds }
                if declined == newDeclined { declined = oldDeclined }
                show(old)
            }
        }
    }

    private func show(_ path: String) {
        editingGroups = false
        shelf = CategoryTree.components(path).first ?? path
        section = path
    }
}

private struct OfferKey: Equatable {
    let recipes: [Recipe]
    let section: String
    let declined: Set<UUID>
}

/// A recipe on a phone's two columns: its picture, or its food on paper, with its name under it where there's room for all of it.
private struct ShelfPicture: View {
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay { RecipeImageView(recipe: recipe) }
                .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                .recipeZoomSource(recipe.id, in: "card", cornerRadius: Radius.medium)
                .lands(once: "card.\(recipe.id)", tilt: -3)
            VStack(alignment: .leading, spacing: 2) {
                Text(recipe.title).appFont(.body, weight: .semibold).lineLimit(2)
                RecipeFacts(recipe: recipe)
            }
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
