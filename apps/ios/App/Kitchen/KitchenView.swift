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
    @Environment(\.openRecipesRoute) private var openRoute
    @Environment(\.appearance) private var appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.referenceDate) private var fixedNow
    @AppStorage(AppSettings.Key.mealtimes) private var mealtimesRaw = ""
    @AppStorage(AppSettings.Key.hiddenMeals) private var hiddenMealsRaw = ""
    private let palette = RecipePalette()
    @State private var clock = Date()
    @State private var colorsLoaded = 0
    @State private var isPastTop = false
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

    private func answer(dishes: [UUID: NextMeal.Dish]) -> NextMeal {
        let queued = library.upNext.compactMap { item -> UUID? in if case .recipe(let recipe) = item { recipe.id } else { nil } }
        let ideas = NextMeal.ideas(upNext: queued, favorites: Set(RecipeCollection.favorites.filter(library.recipes).map(\.id)), dishes: Array(dishes.values))
        return NextMeal.resolve(plan: library.mealPlan, dishes: dishes, ideas: ideas, cooking: cook.cooking(timers: timers.timers),
                                mealtimes: Mealtimes(rawValue: mealtimesRaw), hiddenMeals: hiddenMeals, now: now)
    }

    var body: some View {
        if library.recipes.isEmpty, library.mealPlan.isEmpty || !library.isLoaded || library.waitingCount > 0 {
            KitchenStart(margin: margin)
        } else {
            let dishes = dishes, next = answer(dishes: dishes)
            let week = MealWeek.resolve(plan: library.mealPlan, dishes: dishes, mealtimes: Mealtimes(rawValue: mealtimesRaw), hiddenMeals: hiddenMeals, now: now)
            let dish = NextMealPage(library: library, cook: cook, browsing: browsing, motion: reduceMotion ? Motion.reduced : Motion.settle)(next)
            let _ = colorsLoaded
            let look = DishLook(dish, library: library, palette: palette, scheme: scheme)
            GeometryReader { space in page(Shown(next: next, week: week, dish: dish, look: look), space) }
                .task(id: min(next.nextChange, next.nextClockChange ?? .distantFuture)) { await wake(at: min(next.nextChange, next.nextClockChange ?? .distantFuture)) }
                .onChange(of: scenePhase) { if scenePhase == .active { clock = Date() } }
                .task(id: dish.recipe.map { "\($0.id)-\(String(describing: library.imageStamps[$0.id]))" }) { await warm(dish.recipe) }
                .environment(\.kitchenActions, KitchenActions(open: open, openEntry: openPlanned, show: show))
                .sheet(item: $sheet, onDismiss: finishSwap, content: sheetContent)
        }
    }

    private struct Shown {
        let next: NextMeal
        let week: MealWeek
        let dish: KitchenDish
        let look: DishLook
    }

    private func wake(at date: Date) async {
        guard fixedNow == nil else { return }
        while Date() < date {
            guard (try? await Task.sleep(for: .seconds(max(date.timeIntervalSinceNow, 0.5)))) != nil else { return }
        }
        clock = Date()
    }

    /// Working out a color publishes nothing, so it needs its own nudge.
    private func warm(_ recipe: Recipe?) async {
        guard let recipe, RecipeColorCache.color(for: recipe, in: library) == nil, await RecipeColorCache.load(for: recipe, in: library) != nil else { return }
        withAnimation(reduceMotion ? Motion.reduced : Motion.settle) { colorsLoaded += 1 }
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
        let arrangement = arrangement(space), leads = sections.first == .today
        if case .beside(let side, let fold) = arrangement {
            beside(shown, space, side: side, fold: fold)
        } else {
            scroll {
                if leads {
                    NextMealView(dish: shown.dish, look: shown.look, style: style(arrangement, space), now: now, insets: space.safeAreaInsets, margin: margin)
                        .overlay(alignment: .top) { statusShade(shown.look) }
                        .onGeometryChange(for: Bool.self) { $0.frame(in: .scrollView(axis: .vertical)).maxY < space.safeAreaInsets.top + Radius.page } action: { isPastTop = $0 }
                }
                VStack(alignment: .leading, spacing: KitchenSpace.section) {
                    if !leads { title }
                    KitchenRatingSlot()
                    blocks(leads ? Array(sections.dropFirst()) : sections, shown, arrangement)
                }
                .padding(.top, leads ? KitchenSpace.top : 8)
                .padding(.bottom, KitchenSpace.section)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(canvas, in: UnevenRoundedRectangle(topLeadingRadius: leads ? Radius.page : 0, topTrailingRadius: leads ? Radius.page : 0, style: .continuous))
                .padding(.top, leads ? -Radius.page : 0)
            }
            .ignoresSafeArea(edges: leads ? .top : [])
            .scrollEdgeEffectHidden(leads && !isPastTop, for: .top)
            .modifier(BarColor(scheme: leads && !isPastTop && !browsing.editsBeside ? (shown.look.isDark ? .dark : .light) : nil))
        }
    }

    private func style(_ arrangement: Arrangement, _ space: GeometryProxy) -> NextMealView.Style {
        arrangement == .wide ? .wide(height: space.size.height > space.size.width ? 420 : 340) : .tall
    }

    /// Before a theme sets one, the page is the system's background, which has to be drawn where the dish's color runs behind it.
    private var canvas: AnyShapeStyle { appearance.canvas.map(AnyShapeStyle.init) ?? AnyShapeStyle(.background) }

    private func scroll(@ViewBuilder content: () -> some View) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content() }
        }
        .modifier(KeptScroll(browsing: browsing))
        .refreshable { await refresh() }
        .swipeActionsOutsideLists()
    }

    /// Darkens the photo behind the clock and bar buttons, whatever is in it.
    @ViewBuilder
    private func statusShade(_ look: DishLook) -> some View {
        if look.food == nil {
            LinearGradient(colors: [.black.opacity(0.36), .black.opacity(0)], startPoint: .top, endPoint: .bottom).frame(height: 90).allowsHitTesting(false)
        }
    }

    private var title: some View {
        Text("Kitchen").displayTitle().accessibilityAddTraits(.isHeader).padding(.horizontal, margin)
    }

    private func beside(_ shown: Shown, _ space: GeometryProxy, side: CGFloat, fold: CGFloat) -> some View {
        let leads = sections.first == .today
        let height = space.size.height + space.safeAreaInsets.top + space.safeAreaInsets.bottom
        // The page's rounded edge covers the end of the band.
        let insets = EdgeInsets(top: space.safeAreaInsets.top, leading: space.safeAreaInsets.leading, bottom: space.safeAreaInsets.bottom, trailing: fold == 0 ? Radius.page : 0)
        let blocks = HomeSection.blocks(leads ? Array(sections.dropFirst()) : sections)
        let first = leads ? [] : Array(blocks.prefix(1)), rest = leads ? blocks : Array(blocks.dropFirst())
        return HStack(spacing: 0) {
            Group {
                if leads {
                    ScrollView {
                        NextMealView(dish: shown.dish, look: shown.look, style: .side(height: height), now: now, insets: insets, margin: margin)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                    .scrollIndicators(.hidden)
                    .overlay(alignment: .top) { statusShade(shown.look) }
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
            scroll {
                VStack(alignment: .leading, spacing: fold > 0 ? KitchenSpace.section : KitchenSpace.shortSection) {
                    ForEach(Array(rest.enumerated()), id: \.element.id) { index, block in
                        self.block(block, shown, .beside(side, fold: fold), linkBesideTitle: index == 0)
                        if index == 0 { KitchenRatingSlot() }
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
        .background(alignment: .leading) { if leads { shown.look.band.frame(width: side + (fold == 0 ? Radius.page : 0)) } }
        .ignoresSafeArea()
        .scrollEdgeEffectHidden(true, for: .top)
    }

    // MARK: Sections

    private func blocks(_ sections: [HomeSection], _ shown: Shown, _ arrangement: Arrangement) -> some View {
        ForEach(HomeSection.blocks(sections, pairs: arrangement == .wide)) { block($0, shown, arrangement) }
    }

    @ViewBuilder
    private func block(_ block: HomeBlock, _ shown: Shown, _ arrangement: Arrangement, linkBesideTitle: Bool = false) -> some View {
        switch block {
        case .pages(let pages):
            KitchenPages(pages: pages).padding(.horizontal, margin)
        case .pair(let first, let second):
            if isEmpty(first) || isEmpty(second) {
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

    private var favorites: [Recipe] { RecipeCollection.favorites.filter(library.recipes) }

    private func isEmpty(_ section: HomeSection) -> Bool {
        switch section {
        case .upNext: library.upNext.isEmpty
        case .favorites: favorites.isEmpty
        case .recent: RecentlyViewed.ids(UserDefaults.standard.string(forKey: AppSettings.Key.recentlyViewed) ?? "").allSatisfy { library.recipe(id: $0) == nil }
        default: false
        }
    }

    @ViewBuilder
    private func section(_ section: HomeSection, _ shown: Shown, _ arrangement: Arrangement, margin inset: CGFloat? = nil, linkBesideTitle: Bool = false) -> some View {
        let margin = inset ?? margin
        switch section {
        case .today:
            NextMealView(dish: shown.dish, look: shown.look, style: .card, now: now).padding(.horizontal, margin)
        case .week:
            KitchenWeek(week: shown.week, now: now, isWide: arrangement == .wide, startsAfterToday: sections.contains(.today), margin: margin, linkBesideTitle: linkBesideTitle)
        case .upNext where !library.upNext.isEmpty:
            UpNextRows(limit: inset == nil ? 3 : 4, linkBesideTitle: linkBesideTitle, open: open, recipeMenu: recipeMenu).padding(.horizontal, margin)
        case .favorites where !favorites.isEmpty:
            FavoritesMosaic(recipes: favorites, linkBesideTitle: linkBesideTitle, open: open, recipeMenu: recipeMenu).padding(.horizontal, margin)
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
        case .mealtimes: MealtimesStandIn()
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

/// The place for one dismissible card about rating or sharing the app, right under the dish. Nothing is drawn until that card is here.
struct KitchenRatingSlot: View {
    var body: some View { EmptyView() }
}

/// The status bar and bar buttons match the words on the dish while it's under them.
private struct BarColor: ViewModifier {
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
