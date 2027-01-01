import RecipeKit
import SwiftUI

/// A quiet row that opens a place: a food on its disc, a name and a line.
struct WellRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var hovered = false
    let title: String
    let detail: String
    let food: Food
    var paper: Paper?
    var showsChevron = false

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        HStack(spacing: 12) {
            FoodDisc(food: food, paper: paper, size: 40)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).appFont(.body, weight: .semibold).lineLimit(isLarge ? 2 : 1).minimumScaleFactor(0.85)
                Text(detail).appFont(.subheadline).foregroundStyle(.secondary).lineLimit(isLarge ? nil : 1).minimumScaleFactor(0.85)
                    .monospacedDigit()
                    .contentTransition(.numericText())
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
            if showsChevron { Image(systemName: "chevron.right").appFont(.footnote, weight: .semibold).foregroundStyle(.secondary) }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 64)
        .background(.well, in: shape)
        .background(hovered ? AnyShapeStyle(.well) : AnyShapeStyle(.clear), in: shape)
        .contentShape(shape)
        .onHover { hovered = $0 }
        .accessibilityElement(children: .combine)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.medium, style: .continuous) }
}

/// A page's picture on a disc, with its name and what's waiting under it.
private struct PageLink: View {
    let title: String
    let count: String?
    let food: Food
    let paper: Paper

    var body: some View {
        VStack(spacing: 2) {
            FoodDisc(food: food, paper: paper, size: 52).padding(.bottom, 6)
            Text(title).appFont(.footnote, weight: .semibold)
            if let count {
                Text(count).appFont(.caption).foregroundStyle(.secondary).monospacedDigit().contentTransition(.numericText())
            }
        }
        .lineLimit(1)
        .fixedSize()
        .frame(minWidth: 62, maxWidth: .infinity)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The app's other pages in a row, each with what's waiting there. At the largest sizes, and before there's anything in them, they're rows of their own.
struct KitchenPages: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var feeds: FeedLoader
    @Environment(\.openRecipesRoute) private var openRoute
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.referenceDate) private var referenceDate
    let pages: [HomeSection]
    let margin: CGFloat
    /// Each says what it's for.
    var explains = false

    var body: some View {
        Group {
            if explains || typeSize.isAccessibilitySize {
                VStack(spacing: 10) {
                    ForEach(pages) { page in
                        link(page) { WellRow(title: page.title, detail: detail(page), food: food(page).food, paper: food(page).paper, showsChevron: explains) }
                    }
                }
                .padding(.horizontal, margin)
            } else {
                ViewThatFits(in: .horizontal) {
                    discs.padding(.horizontal, margin)
                    ScrollView(.horizontal) { discs }
                        .contentMargins(.horizontal, margin, for: .scrollContent)
                        .scrollIndicators(.hidden)
                }
            }
        }
        // A fixed date means a staged page, which mustn't go online.
        .task(id: library.feeds.map(\.id)) { if referenceDate == nil, pages.contains(.discoverPage) { await feeds.loadAll(library.feeds) } }
    }

    private var discs: some View {
        HStack(alignment: .top, spacing: 10) {
            ForEach(pages) { page in
                link(page) { PageLink(title: page.title, count: count(page), food: food(page).food, paper: food(page).paper) }
            }
        }
    }

    private func link(_ page: HomeSection, @ViewBuilder label: () -> some View) -> some View {
        Button { if let route = page.route { openRoute(route) } } label: { label() }
            .buttonStyle(.plain)
            .accessibilityIdentifier("kitchen.\(page.rawValue)")
    }

    /// Only what's waiting, as the row is too narrow to say anything else.
    private func count(_ page: HomeSection) -> String? {
        switch page {
        case .groceriesPage: groceriesLeft > 0 ? "\(groceriesLeft) to buy" : nil
        case .discoverPage: newPosts > 0 ? newPostsText : nil
        default: nil
        }
    }

    private var groceriesLeft: Int { library.groceries.count { !$0.isChecked } }
    private var newPosts: Int { feeds.items(for: library.feeds).count { !feeds.isViewed($0.entry) } }
    private var newPostsText: String { newPosts > 99 ? "99+ new" : "\(newPosts) new" }

    private func food(_ page: HomeSection) -> (food: Food, paper: Paper) {
        switch page {
        case .groceriesPage: (.radish, .pea)
        case .discoverPage: (.kiwi, .sky)
        case .planPage: (.egg, .lemon)
        case .drinksPage: (.glass, .berry)
        default: (.farfalle, .tomato)
        }
    }

    private func detail(_ page: HomeSection) -> String {
        switch page {
        case .groceriesPage:
            if explains { return "A shopping list, sorted by aisle" }
            return groceriesLeft == 0 ? "No items" : "\(groceriesLeft) to buy"
        case .discoverPage:
            if explains { return "Follow recipe sites and save from them" }
            return newPosts == 0 ? "Recipe sites" : newPostsText
        case .planPage:
            if explains { return "Give each dinner a day" }
            let today = DayKey.string(from: referenceDate ?? Date())
            let planned = library.mealPlan.count { $0.day >= today }
            return planned == 0 ? "No meals" : "\(planned) planned"
        case .drinksPage:
            let saved = library.favoriteDrinks.count
            return saved == 0 ? "Cocktails" : saved == 1 ? "1 favorite" : "\(saved) favorites"
        default:
            return RecipesHomeView.countText(library.recipes.count)
        }
    }
}
