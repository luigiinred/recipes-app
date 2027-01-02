import RecipeKit
import SwiftUI

/// The Kitchen: what's next on top, the week under it, and the rest in the order someone chose.
struct KitchenView<Other: View, RecipeMenu: View>: View {
    enum Arrangement: Equatable {
        case tall, wide
        /// What's first keeps the leading side, this wide, and the page scrolls next to it.
        case beside(CGFloat, fold: CGFloat)

        var isBeside: Bool { if case .beside = self { true } else { false } }
    }

    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var cook: CookSession
    @EnvironmentObject private var timers: TimerCenter
    @Environment(HomeBrowsing.self) private var browsing
    @Environment(RatingStore.self) private var ratings: RatingStore?
    @Environment(\.openRecipesRoute) private var openRoute
    @Environment(\.appearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.referenceDate) private var fixedNow
    @AppStorage(AppSettings.Key.mealtimes) private var mealtimesRaw = ""
    @AppStorage(AppSettings.Key.hiddenMeals) private var hiddenMealsRaw = ""
    @AppStorage(AppSettings.Key.ratingStyle) private var ratingStyle: RatingStyle = .favorites
    @AppStorage(AppSettings.Key.recentlyViewed) private var openedRaw = ""
    @AppStorage(AppSettings.Key.hiddenHomeSections) private var hiddenSectionsRaw = ""
    @AppStorage(AppSettings.Key.hiddenHighlights) private var hiddenHighlights: String?
    private let palette = RecipePalette()
    @State private var clock = Date()
    @State private var colorsLoaded = 0
    @State private var isPastTop = false
    /// How tall the page links and the week are.
    @State private var firstHeights: [HomeBlock.ID: CGFloat] = [:]
    @State private var sheet: KitchenSheet?
    @State private var swapping: (entry: MealPlanEntry, before: PlanValues)?

    let sections: [HomeSection]
    let margin: CGFloat
    let openEntry: (MealPlanEntry) -> Void
    let open: (UUID) -> Void
    let refresh: () async -> Void
    @ViewBuilder let recipeMenu: (Recipe) -> RecipeMenu
    /// Everything that keeps the layout it has outside the Kitchen, with the margin it should keep.
    @ViewBuilder let other: (HomeSection, CGFloat) -> Other

    private var now: Date { fixedNow ?? clock }
    private var hiddenMeals: Set<Meal> { AppSettings.hiddenMeals(hiddenMealsRaw) }
    private var dishes: [UUID: NextMeal.Dish] { Dictionary(library.recipes.map { ($0.id, NextMeal.Dish($0)) }) { $1 } }

    /// Moved down it's one card, and while recipes are still arriving more pages would appear under someone's thumb.
    private var highlightsOff: Set<Highlights.Kind> {
        let off = HomeSection.highlightsOff(hiddenHighlights, hidden: hiddenSectionsRaw)
        return sections.first == .today && library.waitingCount == 0 ? off : off.union(Highlights.Kind.allCases.filter { $0 != .now })
    }

    private func input(_ dishes: [UUID: NextMeal.Dish], now: Date) -> Highlights.Input {
        Highlights.Input(recipes: library.recipes, dishes: dishes, plan: library.mealPlan, upNext: library.upNext, cooking: cook.cooking(timers: timers.timers),
                         opened: RecentlyOpened(rawValue: openedRaw).dates, off: highlightsOff, ratingStyle: ratingStyle,
                         mealtimes: Mealtimes(rawValue: mealtimesRaw), hiddenMeals: hiddenMeals, now: now)
    }

    private func choosePages(keepingPlace: Bool = false) {
        let chosen = Highlights.resolve(input(dishes, now: fixedNow ?? Date()))
        browsing.kitchenIdea = nil
        browsing.highlights = chosen
        browsing.chosenAt = fixedNow ?? Date()
        if !keepingPlace || browsing.kitchenPage.map({ chosen[$0] == nil }) ?? true { browsing.kitchenPage = chosen.pages.first?.id }
    }

    var body: some View {
        if library.recipes.isEmpty, library.mealPlan.isEmpty || !library.isLoaded || library.waitingCount > 0 {
            KitchenStart(pages: sections.filter(\.isPage), margin: margin, refresh: refresh)
        } else {
            let dishes = dishes, input = input(dishes, now: now)
            let highlights = (browsing.highlights ?? .resolve(input)).updated(input)
            let week = MealWeek.resolve(plan: library.mealPlan, dishes: dishes, mealtimes: input.mealtimes, hiddenMeals: hiddenMeals, now: now)
            let _ = colorsLoaded
            let shown = Shown(pages: pages(highlights), week: week, showing: browsing.kitchenPage)
            let next: NextMeal? = if case .now(let next)? = highlights[.now]?.reason { next } else { nil }
            let change = next.map { min($0.nextChange, $0.nextClockChange ?? .distantFuture) } ?? tomorrow
            GeometryReader { space in page(shown, space) }
                .task(id: change) { await wake(at: change) }
                .onAppear {
                    guard library.isLoaded else { return }
                    if browsing.highlights == nil { choosePages(keepingPlace: true) } else { choosePagesForNewDay() }
                    if !browsing.hasOfferedCard { offerCard() }
                }
                .onChange(of: library.isLoaded) {
                    guard $1 else { return }
                    choosePages(keepingPlace: true)
                    offerCard()
                }
                .onChange(of: isCooking) { if $1 { withAnimation(reduceMotion ? Motion.reduced : Motion.settle) { ratings?.stepAside() } } }
                .onChange(of: highlightsOff) { choosePages(keepingPlace: true) }
                .onChange(of: input.cooking?.recipeID) { if $1 != nil { choosePages() } }
                .onChange(of: scenePhase) { scenePhaseChanged() }
                .onChange(of: shown.pages.first { $0.id == .now }?.dish.ideaID) { if let id = $1 { browsing.kitchenIdea = id } }
                .task(id: shown.pages.compactMap(\.dish.recipe).map { "\($0.id)-\(String(describing: library.imageStamps[$0.id]))" }) {
                    for page in shown.pages { await warm(page.dish.recipe) }
                }
                .environment(\.kitchenActions, KitchenActions(open: open, openEntry: openPlanned, show: show))
                .sheet(item: $sheet, onDismiss: finishSwap, content: sheetContent)
        }
    }

    private struct Shown {
        let pages: [KitchenPage]
        let week: MealWeek
        let showing: Highlights.Kind?

        var page: KitchenPage? { pages.first { $0.id == showing } ?? pages.first }
        var next: KitchenPage? { pages.first { $0.id == .now } }
    }

    private func pages(_ highlights: Highlights) -> [KitchenPage] {
        let factory = NextMealPage(library: library, cook: cook, browsing: browsing, motion: reduceMotion ? Motion.reduced : Motion.settle)
        return highlights.pages.compactMap { page in
            let dish: KitchenDish? = if case .now(let next) = page.reason { factory(next) } else { factory.highlight(page, now: now, open: open) }
            return dish.map { KitchenPage(id: page.id, dish: $0, look: DishLook($0, library: library, palette: palette, scheme: scheme)) }
        }
    }

    private func scenePhaseChanged() {
        // A Mac window in the background is only inactive.
        guard scenePhase == .active else { browsing.leftAt = browsing.leftAt ?? Date(); return }
        clock = Date()
        let wasAway = browsing.leftAt.map { Date().timeIntervalSince($0) >= Highlights.keptFor } ?? false, isNewVisit = wasAway || isNewDay
        if wasAway { choosePages() } else { choosePagesForNewDay() }
        if isNewVisit { offerCard() }
        browsing.leftAt = nil
    }

    private var tomorrow: Date { Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now)) ?? .distantFuture }

    private var isNewDay: Bool { browsing.chosenAt.map { !Calendar.current.isDate($0, inSameDayAs: fixedNow ?? Date()) } ?? false }

    private func choosePagesForNewDay() { if isNewDay { choosePages() } }

    private func wake(at date: Date) async {
        guard fixedNow == nil else { return }
        while Date() < date {
            guard (try? await Task.sleep(for: .seconds(max(date.timeIntervalSinceNow, 0.5)))) != nil else { return }
        }
        clock = Date()
        choosePagesForNewDay()
    }

    /// Working out a color publishes nothing, so it needs its own nudge.
    private func warm(_ recipe: Recipe?) async {
        guard let recipe, !RecipeColorCache.isKnown(recipe, in: library), await RecipeColorCache.load(for: recipe, in: library) != nil else { return }
        withAnimation(reduceMotion ? Motion.reduced : Motion.settle) { colorsLoaded += 1 }
    }

    // MARK: The rating card

    private var isCooking: Bool { !timers.timers.isEmpty || cook.cooking(timers: timers.timers).map { $0.expires > now } ?? false }

    private func offerCard() {
        browsing.hasOfferedCard = true
        ratings?.kitchenOpened(savedRecipes: library.recipes.count { !$0.isIdea }, isBusy: isCooking || library.waitingCount > 0 || browsing.editsBeside || isNextToNote)
    }

    /// An empty section explains itself in a card of its own, and two in a row would be a lot to ask.
    private var isNextToNote: Bool {
        switch sections.first(where: { $0 != .today && !$0.isPage }) {
        case .upNext: library.upNext.isEmpty
        case .favorites: RecipeCollection.favorites.filter(library.recipes).isEmpty
        case .feeds: library.feeds.isEmpty
        default: false
        }
    }

    @ViewBuilder
    private func ratingCard(_ shown: Shown, isRow: Bool = false) -> some View {
        if let card = ratings?.card, !browsing.editsBeside {
            RatingCard(card: card, color: leads(shown) ? shown.page?.look.color : nil, isRow: isRow).padding(.horizontal, margin).transition(.opacity)
        }
    }

    // MARK: Layout

    private func arrangement(_ space: GeometryProxy) -> Arrangement {
        let full = CGSize(width: space.size.width + space.safeAreaInsets.leading + space.safeAreaInsets.trailing,
                          height: space.size.height + space.safeAreaInsets.top + space.safeAreaInsets.bottom)
        if let fold = space.verticalFold { return .beside(fold.minX + space.safeAreaInsets.leading, fold: fold.width) }
        if full.height < 500, space.size.width >= 560, !typeSize.isAccessibilitySize { return .beside(full.width * 0.43, fold: 0) }
        return space.size.width >= 700 ? .wide : .tall
    }

    @ViewBuilder
    private func page(_ shown: Shown, _ space: GeometryProxy) -> some View {
        let arrangement = arrangement(space), leads = leads(shown)
        // A folded Duo keeps its clock and bar buttons down this side, over the page.
        let bar = leads ? space.safeAreaInsets.trailing : 0
        if case .beside(let side, let fold) = arrangement {
            beside(shown, space, side: side, fold: fold)
        } else {
            scroll(inset: leads ? space.safeAreaInsets.top : 0, fruit: leads ? shown.page?.look.pulledFruit : nil) {
                if leads {
                    top(shown, style: style(arrangement, space), width: space.size.width + bar, insets: space.safeAreaInsets, room: room(space))
                        .overlay(alignment: .top) { if let look = shown.page?.look, look.food == nil { StatusShade() } }
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).maxY < space.safeAreaInsets.top + Radius.page } action: { isPastTop = $0 }
                }
                VStack(alignment: .leading, spacing: KitchenSpace.section) {
                    if !leads { title }
                    let blocks = HomeSection.blocks(rest(shown), pairs: arrangement == .wide), links = blocks.first?.isPages == true ? 1 : 0
                    ForEach(blocks.prefix(links)) { block($0, shown, arrangement) }
                    ratingCard(shown, isRow: arrangement == .wide)
                    ForEach(blocks.dropFirst(links)) { block($0, shown, arrangement) }
                }
                .padding(.top, leads ? KitchenSpace.top : 8)
                .padding(.bottom, KitchenSpace.section)
                .padding(.trailing, bar)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(canvas, in: UnevenRoundedRectangle(topLeadingRadius: leads ? Radius.page : 0, topTrailingRadius: leads ? Radius.page : 0, style: .continuous))
                .padding(.top, leads ? -Radius.page : 0)
            }
            .background {
                // Behind a pull down at the top; the page covers the rest.
                if leads { VStack(spacing: 0) { shown.page?.look.band; Color.clear }.ignoresSafeArea() }
            }
            .ignoresSafeArea(edges: leads ? [.top, .trailing] : [])
            .scrollEdgeEffectHidden(leads && !isPastTop, for: .top)
            .modifier(BarColor(scheme: leads && !isPastTop && !browsing.editsBeside ? (shown.page?.look.isDark == false ? .light : .dark) : nil))
        }
    }

    private func leads(_ shown: Shown) -> Bool { sections.first == .today && !shown.pages.isEmpty }

    /// Everything under the top, or all of it when nothing is on top.
    private func rest(_ shown: Shown) -> [HomeSection] { sections.filter { $0 != .today || (!leads(shown) && shown.next != nil) } }

    private func top(_ shown: Shown, style: NextMealView.Style, width: CGFloat, insets: EdgeInsets, room: BandRoom? = nil) -> some View {
        KitchenHighlights(pages: shown.pages, showing: Binding { shown.page?.id ?? .now } set: { browsing.kitchenPage = $0 }, style: style, width: width,
                          now: now, insets: insets, margin: margin, room: room, isPaused: isPastTop || sheet != nil || browsing.editsBeside, recipeMenu: recipeMenu)
    }

    /// Only where the buttons float over the page, and the page links and the week come first, in either order.
    private func room(_ space: GeometryProxy) -> BandRoom? {
        guard space.size.width < 500, !typeSize.isAccessibilitySize, let firsts else { return nil }
        return BandRoom(end: firstEnd(firsts) ?? 416, buttons: space.size.height + space.safeAreaInsets.top + 16)
    }

    /// The page links and the week, when they come first.
    private var firsts: [HomeBlock.ID]? {
        let blocks = HomeSection.blocks(sections).dropFirst().prefix(2)
        return blocks.count == 2 && blocks.contains(where: \.isPages) && blocks.contains { $0.id == HomeSection.week.rawValue } ? blocks.map(\.id) : nil
    }

    /// Where the two would end on the page. A card between them leaves this alone, so it never moves the dish.
    private func firstEnd(_ firsts: [HomeBlock.ID]) -> CGFloat? {
        let heights = firsts.compactMap { firstHeights[$0] }
        return heights.count == firsts.count ? (KitchenSpace.top + heights.reduce(0, +) + KitchenSpace.section).rounded() : nil
    }

    private func style(_ arrangement: Arrangement, _ space: GeometryProxy) -> NextMealView.Style {
        arrangement == .wide ? .wide(height: space.size.height > space.size.width ? 420 : 340) : .tall
    }

    /// Before a theme sets one, the page is the system's background, which has to be drawn where the dish's color runs behind it.
    private var canvas: AnyShapeStyle { appearance.canvas.map(AnyShapeStyle.init) ?? AnyShapeStyle(.background) }

    private func scroll(inset: CGFloat, fruit: SliceMotion.Fruit? = nil, @ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content() }
        }
        .modifier(KeptScroll(browsing: browsing))
        .fruitRefreshable(inset: inset, fruit: fruit) {
            await refresh()
            choosePages(keepingPlace: true)
        }
        .swipeActionsOutsideLists()
    }

    private var title: some View {
        Text("Kitchen").displayTitle().accessibilityAddTraits(.isHeader).padding(.horizontal, margin)
    }

    private func beside(_ shown: Shown, _ space: GeometryProxy, side: CGFloat, fold: CGFloat) -> some View {
        let leads = leads(shown)
        let height = space.size.height + space.safeAreaInsets.top + space.safeAreaInsets.bottom
        // The page's rounded edge covers the end of the band.
        let insets = EdgeInsets(top: space.safeAreaInsets.top, leading: space.safeAreaInsets.leading, bottom: space.safeAreaInsets.bottom, trailing: fold == 0 ? Radius.page : 0)
        let blocks = HomeSection.blocks(self.rest(shown))
        let first = leads ? [] : Array(blocks.prefix(1)), rest = leads ? blocks : Array(blocks.dropFirst())
        return HStack(spacing: 0) {
            Group {
                if leads {
                    ScrollView {
                        top(shown, style: .side(height: height), width: side, insets: insets)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                    .overlay(alignment: .top) { if let look = shown.page?.look, look.food == nil { StatusShade() } }
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 20) {
                            title
                            ForEach(first) { block($0, shown, .beside(side, fold: fold)) }
                        }
                        .padding(.top, space.safeAreaInsets.top + 8)
                        .padding(.bottom, 24)
                        .padding(.leading, space.safeAreaInsets.leading)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
            }
            .frame(width: side)
            if fold > 0 { Color.clear.frame(width: fold) } else if !leads { Divider() }
            scroll(inset: space.safeAreaInsets.top) {
                VStack(alignment: .leading, spacing: fold > 0 ? KitchenSpace.section : KitchenSpace.shortSection) {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { index, block in
                        self.block(block, shown, .beside(side, fold: fold), linkBesideTitle: index == 0)
                        if index == 0 { ratingCard(shown) }
                    }
                }
                .padding(.top, fold > 0 ? max(space.safeAreaInsets.top, 20) : rest.first?.hasHeading == false ? space.safeAreaInsets.top + 8 : max(space.safeAreaInsets.top - KitchenSpace.barRow, 16))
                .padding(.bottom, space.safeAreaInsets.bottom + 12)
                .padding(.trailing, space.safeAreaInsets.trailing)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .background(canvas)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: leads && fold == 0 ? Radius.page : 0, bottomLeadingRadius: leads && fold == 0 ? Radius.page : 0, style: .continuous))
            .padding(.leading, leads && fold == 0 ? -Radius.page : 0)
        }
        .background(alignment: .leading) { if leads { shown.page?.look.band.frame(width: side + (fold == 0 ? Radius.page : 0)) } }
        .ignoresSafeArea()
        .scrollEdgeEffectHidden(true, for: .top)
    }

    // MARK: Sections

    /// Only the measured blocks get a modifier, as it would give an empty section a gap of its own.
    @ViewBuilder
    private func block(_ block: HomeBlock, _ shown: Shown, _ arrangement: Arrangement, linkBesideTitle: Bool = false) -> some View {
        if firsts?.contains(block.id) == true {
            content(block, shown, arrangement, linkBesideTitle: linkBesideTitle)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { firstHeights[block.id] = $0 }
        } else {
            content(block, shown, arrangement, linkBesideTitle: linkBesideTitle)
        }
    }

    @ViewBuilder
    private func content(_ block: HomeBlock, _ shown: Shown, _ arrangement: Arrangement, linkBesideTitle: Bool = false) -> some View {
        switch block {
        case .pages(let pages):
            KitchenPages(pages: pages, margin: margin)
        case .pair(let first, let second):
            if isEmpty(first, shown) || isEmpty(second, shown) {
                section(first, shown, arrangement)
                section(second, shown, arrangement)
            } else {
                HStack(alignment: .top, spacing: 40) {
                    section(first, shown, arrangement, margin: 0).frame(maxWidth: .infinity)
                    section(second, shown, arrangement, margin: 0).frame(maxWidth: .infinity)
                }
                .padding(.horizontal, margin)
            }
        case .section(let section):
            self.section(section, shown, arrangement, linkBesideTitle: linkBesideTitle)
        }
    }

    /// Leaves out what's on top, if there are others.
    private func favorites(_ shown: Shown) -> [Recipe] {
        let all = RecipeCollection.favorites.filter(library.recipes), top = Set(leads(shown) ? shown.pages.compactMap(\.dish.recipe?.id) : [])
        let others = all.filter { !top.contains($0.id) }
        return others.isEmpty ? all : others
    }

    private func isEmpty(_ section: HomeSection, _ shown: Shown) -> Bool {
        switch section {
        case .upNext: library.upNext.isEmpty
        case .favorites: favorites(shown).isEmpty
        case .recent: RecentlyOpened(rawValue: openedRaw).ids.allSatisfy { library.recipe(id: $0) == nil }
        default: false
        }
    }

    @ViewBuilder
    private func section(_ section: HomeSection, _ shown: Shown, _ arrangement: Arrangement, margin inset: CGFloat? = nil, linkBesideTitle: Bool = false) -> some View {
        let margin = inset ?? margin, isAlone = inset == nil
        switch section {
        case .today:
            if let next = shown.next { NextMealView(dish: next.dish, look: next.look, style: .card, now: now).rises(once: "today").padding(.horizontal, margin) }
        case .week:
            KitchenWeek(week: shown.week, now: now, isWide: arrangement == .wide, startsAfterToday: shown.next != nil, margin: margin, linkBesideTitle: linkBesideTitle)
        case .upNext where !library.upNext.isEmpty:
            UpNextRows(limit: isAlone && arrangement != .wide ? 3 : 4, columns: isAlone && arrangement == .wide ? 2 : 1, linkBesideTitle: linkBesideTitle, open: open, recipeMenu: recipeMenu).padding(.horizontal, margin)
        case .favorites where !favorites(shown).isEmpty:
            FavoritesMosaic(recipes: favorites(shown), linkBesideTitle: linkBesideTitle, open: open, recipeMenu: recipeMenu).padding(.horizontal, margin)
        default:
            other(section, margin)
        }
    }

    // MARK: Actions

    private func openPlanned(_ entry: MealPlanEntry) {
        if let id = entry.recipeID, library.recipe(id: id) != nil { open(id) } else { openEntry(entry) }
    }

    private func show(_ new: KitchenSheet) {
        if case .allRecipes(_, _, let entry?) = new { swapping = (entry, library.planValues()) }
        sheet = new
    }

    private func finishSwap() {
        if let swapping { KitchenPlanner(library: library, cook: cook).finishSwap(swapping.entry, since: swapping.before) }
        swapping = nil
    }

    @ViewBuilder
    private func sheetContent(_ sheet: KitchenSheet) -> some View {
        switch sheet {
        case .allRecipes(let day, let meal, _): AddToPlanSheet(destination: .day(day), meal: meal)
        case .groceries(let recipe): AddToGroceriesSheet(recipe: recipe)
        case .anotherDay(let recipe): AddToCalendarSheet(recipe: recipe)
        case .mealtimes: MealtimesSheet()
        case .settings: SettingsView()
        }
    }
}

/// The Kitchen's white space, as it's seen: rows take their own padding back out of it.
enum KitchenSpace {
    static let section: CGFloat = 40
    /// Between sections on a short screen.
    static let shortSection: CGFloat = 32
    static let heading: CGFloat = 16
    /// From a heading level with the bar buttons to the bar's lower edge.
    static let barRow: CGFloat = 38
    /// From the page's edge to its first heading.
    static let top: CGFloat = 32
}

/// The status bar and bar buttons match the words on the dish while it's under them.
struct BarColor: ViewModifier {
    let scheme: ColorScheme?

    func body(content: Content) -> some View {
        #if os(iOS)
        content.toolbarColorScheme(scheme, for: .navigationBar)
        #else
        content
        #endif
    }
}

/// Leaves the page where it was when a search took its place.
private struct KeptScroll: ViewModifier {
    let browsing: HomeBrowsing
    @State private var position = ScrollPosition()
    @State private var isBack = false

    func body(content: Content) -> some View {
        content
            .scrollPosition($position)
            .onAppear {
                if browsing.kitchenOffset > 0 { position.scrollTo(y: browsing.kitchenOffset) }
                isBack = true
            }
            .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, offset in if isBack { browsing.kitchenOffset = offset } }
    }
}

/// Darkens the photo behind the clock and bar buttons, whatever is in it.
private struct StatusShade: View {
    @Environment(\.refreshRoom) private var room

    var body: some View {
        LinearGradient(colors: [.black.opacity(0.36), .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 90)
            .visualEffect { [room] content, proxy in content.offset(y: -max(proxy.frame(in: .scrollView(axis: .vertical)).minY + room, 0)) }
            .allowsHitTesting(false)
    }
}
