import RecipeKit
import SwiftUI

/// The orders a shelf can take. The bar holds the first three; the rest are in the page's menu.
enum ShelfSort: String, CaseIterable {
    case newest, name, lastViewed, rating, quickest, shuffle

    static let inBar: [ShelfSort] = [.newest, .name, .lastViewed]
    static let inMenu: [ShelfSort] = allCases.filter { !inBar.contains($0) }

    /// Names stay one list for the letters beside them, and a shuffle mixes everything.
    var isGrouped: Bool { self != .name && self != .shuffle }

    var title: String {
        switch self {
        case .newest: "Newest"
        case .name: "A–Z"
        case .lastViewed: "Last Viewed"
        case .rating: RecipeSort.rating.title
        case .quickest: RecipeSort.quickest.title
        case .shuffle: RecipeSort.shuffle.title
        }
    }

    var symbol: String {
        switch self {
        case .newest: RecipeSort.recent.symbol
        case .name: RecipeSort.title.symbol
        case .lastViewed: "eye"
        case .rating: RecipeSort.rating.symbol
        case .quickest: RecipeSort.quickest.symbol
        case .shuffle: RecipeSort.shuffle.symbol
        }
    }

    func sections(_ recipes: [Recipe], opened: RecentlyOpened, seed: Int, now: Date) -> [ShelfSection] {
        guard !recipes.isEmpty else { return [] }
        return switch self {
        case .newest: ShelfSection.months(recipes, now: now)
        case .name: ShelfSection.letters(recipes)
        case .lastViewed: ShelfSection.viewed(recipes, opened: opened, rest: "Not viewed yet")
        case .rating: ShelfSection.split(RecipeSort.rating.sorted(recipes), rest: "Not rated yet") { $0.rating != nil || $0.isFavorite }
        case .quickest: ShelfSection.split(RecipeSort.quickest.sorted(recipes), rest: "No time yet") { $0.totalMinutes != nil }
        case .shuffle: [ShelfSection(id: "shuffled", recipes: RecipeSort.shuffle.sorted(recipes, seed: seed))]
        }
    }

    /// The line under a recipe: what the order goes by, then its time and `section`, and what every recipe has when it has none of those.
    func note(for recipe: Recipe, section: String?, opened: RecentlyOpened, now: Date) -> String {
        // Narrow columns should break between facts, not inside one.
        func whole(_ fact: String) -> String { fact.replacingOccurrences(of: " ", with: "\u{00A0}") }
        let time = recipe.totalMinutes.map { whole(RecipeDetailView.duration($0)) }
        let added = whole("Added \(Self.day(recipe.createdAt, now: now))")
        let known: [String?] = switch self {
        case .newest: [added, time]
        case .lastViewed: [opened.dates[recipe.id].map { whole("Viewed \(Self.day($0, now: now))") }, time, section]
        default: [time, section]
        }
        let facts = known.compactMap { $0 }
        guard facts.isEmpty else { return facts.joined(separator: " · ") }
        let count = recipe.ingredients.count
        return count == 0 ? added : count == 1 ? "1 ingredient" : "\(count) ingredients"
    }

    static func day(_ date: Date, now: Date, calendar: Calendar = .current) -> String {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? 0
        if days == 0 { return String(localized: "today") }
        if days == 1 { return String(localized: "yesterday") }
        let style = Date.FormatStyle.dateTime.month(.abbreviated)
        return date.formatted(calendar.isDate(date, equalTo: now, toGranularity: .year) ? style.day() : style.year())
    }
}

/// One tap per order, then the switch between rows and pictures.
struct ShelfBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Namespace private var space
    let sort: ShelfSort
    @Binding var showsCards: Bool
    let paper: Paper
    let choose: (ShelfSort) -> Void

    private var choices: [ShelfSort] { ShelfSort.inBar + (ShelfSort.inBar.contains(sort) ? [] : [sort]) }

    var body: some View {
        HStack(spacing: 8) {
            ViewThatFits(in: .horizontal) {
                segments
                ScrollView(.horizontal) { segments }.scrollIndicators(.hidden)
            }
            .padding(4)
            .background(.well, in: Capsule())
            .clipShape(Capsule())
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Sort By")
            if !typeSize.isAccessibilitySize { layoutButton }
        }
        .frame(maxWidth: 460)
        .haptic(.tick, trigger: sort)
        .haptic(.tick, trigger: showsCards)
    }

    private var segments: some View {
        HStack(spacing: 0) {
            ForEach(choices, id: \.self) { choice in
                let isOn = choice == sort
                Button { withAnimation(reduceMotion ? Motion.reduced : Motion.turn) { choose(choice) } } label: {
                    Text(choice.title)
                        .appFont(.subheadline, weight: isOn ? .bold : .semibold)
                        .lineLimit(1)
                        .fixedSize()
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .foregroundStyle(isOn ? paper.label : .primary)
                        .background { if isOn { Capsule().fill(paper.fill).matchedGeometryEffect(id: "chosen", in: space) } }
                        .contentShape(Rectangle().inset(by: -4))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }

    private var layoutButton: some View {
        Button { withAnimation(reduceMotion ? Motion.reduced : Motion.turn) { showsCards.toggle() } } label: {
            Image(systemName: showsCards ? "list.bullet" : "square.grid.2x2")
                .appFont(.body, weight: .semibold)
                .contentTransition(.symbolEffect(.replace))
                .foregroundStyle(.primary)
                .frame(width: 44, height: 44)
                .background(.well, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(showsCards ? "Show as List" : "Show as Cards")
    }
}
