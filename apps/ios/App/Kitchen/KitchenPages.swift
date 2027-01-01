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

/// The app's other pages, two across on iPhone, each with what's waiting there.
struct KitchenPages: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var feeds: FeedLoader
    @Environment(\.openRecipesRoute) private var openRoute
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.referenceDate) private var referenceDate
    let pages: [HomeSection]
    /// Before there's anything in them: one to a row, each saying what it's for.
    var explains = false

    private var rows: [[HomeSection]] {
        let across = explains || typeSize.isAccessibilitySize ? 1 : 2
        return stride(from: 0, to: pages.count, by: across).map { Array(pages[$0..<min($0 + across, pages.count)]) }
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: 10) {
                    ForEach(row) { page in
                        Button { if let route = page.route { openRoute(route) } } label: {
                            WellRow(title: page.title, detail: detail(page), food: food(page).food, paper: food(page).paper, showsChevron: explains)
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("kitchen.\(page.rawValue)")
                    }
                }
            }
        }
        // A fixed date means a staged page, which mustn't go online.
        .task(id: library.feeds.map(\.id)) { if referenceDate == nil, pages.contains(.discoverPage) { await feeds.loadAll(library.feeds) } }
    }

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
            let left = library.groceries.count { !$0.isChecked }
            return left == 0 ? "Nothing to buy" : "\(left) to buy"
        case .discoverPage:
            if explains { return "Follow recipe sites and save from them" }
            let new = feeds.items(for: library.feeds).count { !feeds.isViewed($0.entry) }
            return new == 0 ? "Recipe sites" : new > 99 ? "99+ new" : "\(new) new"
        case .planPage:
            if explains { return "Give each dinner a day" }
            let today = DayKey.string(from: referenceDate ?? Date())
            let planned = library.mealPlan.count { $0.day >= today }
            return planned == 0 ? "Nothing planned" : "\(planned) planned"
        case .drinksPage:
            let saved = library.favoriteDrinks.count
            return saved == 0 ? "Cocktails" : saved == 1 ? "1 favorite" : "\(saved) favorites"
        default:
            return RecipesHomeView.countText(library.recipes.count)
        }
    }
}
