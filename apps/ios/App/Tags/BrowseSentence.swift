import RecipeKit
import SwiftUI

/// What each blank of the sentence can say and how many recipes each choice leaves, leaving out the ones with none.
struct BrowseChoices: Equatable {
    struct Count: Equatable { var all = 0, guessed = 0 }

    static let times = [15, 30, 45, 60, 120]

    var facts: [String: Count] = [:]
    var liked = 0
    /// By lowercased path, sections included.
    var shelves: [String: Int] = [:]
    var times: [Int: Int] = [:]

    init() {}

    init(recipes: [Recipe], facts known: [UUID: [RecipeFact]], filter: HomeFilter, style: RatingStyle) {
        for recipe in filter.apply(recipes, style: style, facts: known) {
            if QuickFilter.liked.matches(recipe, style) { liked += 1 }
            let found = known[recipe.id] ?? []
            for fact in found { facts[fact.name, default: Count()].add(isGuess: fact.isGuess) }
            for tag in Set(recipe.tags) where !found.contains(where: { $0.name == RecipeTags.factName(tag) }) { facts[tag, default: Count()].add(isGuess: false) }
        }
        var anyMeal = filter
        anyMeal.scope = .all
        for recipe in anyMeal.apply(recipes, style: style, facts: known) {
            var paths = Set<String>()
            for parts in recipe.tags.map(CategoryTree.components) {
                for depth in parts.indices { paths.insert(parts[...depth].joined(separator: "/").lowercased()) }
            }
            for path in paths { shelves[path, default: 0] += 1 }
        }
        var anyTime = filter
        anyTime.maxMinutes = HomeFilter.timeLimit
        let minutes = anyTime.apply(recipes, style: style, facts: known).compactMap(\.totalMinutes)
        for limit in Self.times { times[limit] = minutes.filter { $0 <= limit }.count }
    }
}

private extension BrowseChoices.Count {
    mutating func add(isGuess: Bool) {
        all += 1
        if isGuess { guessed += 1 }
    }
}

extension HomeFilter {
    /// The shelf or section the sentence names, when the scope is one.
    func shelf(in tree: [CategoryNode], kinds: TagKinds) -> String? {
        guard case .category(let path) = scope, let root = CategoryTree.components(path).first else { return nil }
        guard CategoryTree.components(path).count == 1, let node = CategoryTree.node(at: root, in: tree) else { return path }
        return kinds.isFact(node) ? nil : path
    }

    func kindWords(_ style: RatingStyle) -> String? {
        let facts = (RecipeTags.factNames.filter(guessed.contains).map { $0.lowercased() } + guessed.filter { !RecipeTags.isFactName($0) }.sorted())
        let liked = quick.contains(.liked) ? (style == .stars ? "top rated" : facts.isEmpty ? "favorites" : "favorite") : nil
        let words = ([liked].compactMap { $0 } + facts).joined(separator: " ")
        return words.isEmpty ? nil : words
    }

    /// How a shelf reads inside the sentence: meals in lowercase, a name of the cook's own as they wrote it.
    static func shelfWords(_ path: String) -> String {
        CategoryTree.components(path).map { name in
            !name.contains(" ") && (FoodMatcher.food(forShelf: name) != nil || RecipeTags.isFactName(name)) ? name.lowercased() : name
        }
            .joined(separator: " › ")
    }

    static func timeWords(_ minutes: Int) -> String { "under \(Self.minutes(minutes))" }

    struct Leftover: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let remove: (inout HomeFilter) -> Void
    }

    /// What's applied that the sentence has no blank for.
    func leftovers(in tree: [CategoryNode], kinds: TagKinds, style: RatingStyle) -> [Leftover] {
        var found: [Leftover] = []
        if scope != .all, shelf(in: tree, kinds: kinds) == nil {
            found.append(Leftover(id: "scope", title: scope.title, symbol: scope.symbol) { $0.scope = .all })
        }
        for chip in QuickFilter.allCases.filter({ $0 != .liked && quick.contains($0) }).map(QuickChip.filter) + tags.sorted().map(QuickChip.tag) {
            found.append(Leftover(id: chip.token, title: chip.title(style), symbol: chip.symbol(style)) { $0.toggle(chip) })
        }
        return found
    }
}

/// "Show me vegetarian for dinner in under 45 min." Each underlined word is a menu that narrows the recipes below it.
struct BrowseSentence: View {
    fileprivate enum Blank: String { case kind, meal, time }
    private enum Part: Hashable { case word(String), blank(Blank), newLine }

    @EnvironmentObject private var library: RecipeLibrary
    @Environment(HomeBrowsing.self) private var browsing
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @StoredTagKinds private var kinds
    @Binding var filter: HomeFilter
    let style: RatingStyle
    @State private var choices = BrowseChoices()

    /// One string, so a translation can put the blanks in its own order.
    private static let parts: [Part] = {
        let sentence = String(localized: "Show me [kind]\nfor [meal]\nin [time]", comment: "Keep [kind], [meal] and [time] as they are; each becomes a menu. Each line stands on its own row on a phone.")
        return Array(sentence.split(separator: "\n").map { line in
            line.split(separator: " ").map { word in
                Blank(rawValue: word.trimmingCharacters(in: CharacterSet(charactersIn: "[]"))).flatMap { word.hasPrefix("[") ? .blank($0) : nil } ?? .word(String(word))
            }
        }.joined(separator: [.newLine]))
    }()

    var body: some View {
        let leftovers = filter.leftovers(in: library.categoryTree, kinds: kinds, style: style)
        VStack(alignment: .leading, spacing: 12) {
            if typeSize.isAccessibilitySize { rows } else { sentence }
            if !leftovers.isEmpty {
                ChipFlow {
                    ForEach(leftovers) { leftover in
                        Button { change { leftover.remove(&$0) } } label: {
                            HStack(spacing: 6) {
                                Text(leftover.title)
                                Image(systemName: "xmark").appFont(.caption2, weight: .bold)
                            }
                            .shelfChip(isOn: false)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Remove \(leftover.title)")
                    }
                }
            }
        }
        .sensoryFeedback(.selection, trigger: filter)
        .task(id: ChoiceKey(recipes: library.recipes, facts: browsing.factsVersion, filter: filter, style: style)) {
            let recipes = library.recipes, facts = browsing.facts, filter = filter, style = style
            let found = await Task.detached { BrowseChoices(recipes: recipes, facts: facts, filter: filter, style: style) }.value
            if !Task.isCancelled { choices = found }
        }
    }

    private struct ChoiceKey: Equatable {
        let recipes: [Recipe], facts: Int, filter: HomeFilter, style: RatingStyle
    }

    private var sentence: some View {
        SentenceLayout {
            ForEach(Array(Self.parts.enumerated()), id: \.offset) { _, part in
                switch part {
                case .word(let word): Text(word).appFont(.title, weight: .semibold).accessibilityHidden(true)
                case .blank(let blank): menu(blank) { SentenceBlank(text: words(blank), isSet: isSet(blank)) }
                case .newLine: Color.clear.frame(width: 0, height: 0).layoutValue(key: SentenceBreak.self, value: true).accessibilityHidden(true)
                }
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var rows: some View {
        VStack(spacing: 8) {
            ForEach([Blank.kind, .meal, .time], id: \.self) { blank in
                menu(blank) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(blank.title).appFont(.subheadline).foregroundStyle(Color.secondary)
                            Text(words(blank).capitalizedFirst).appFont(.title3, weight: .semibold)
                                .foregroundStyle(isSet(blank) ? AnyShapeStyle(.tint) : AnyShapeStyle(Color.primary))
                                .multilineTextAlignment(.leading)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.down").appFont(.footnote, weight: .bold).foregroundStyle(.tint)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.well, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                }
            }
        }
    }

    private func menu(_ blank: Blank, @ViewBuilder label: () -> some View) -> some View {
        Menu {
            switch blank {
            case .kind: kindItems
            case .meal: mealItems
            case .time: timeItems
            }
        } label: { label() }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .menuOrder(.fixed)
        .accessibilityLabel(blank.title)
        .accessibilityValue(words(blank))
        .accessibilityIdentifier("browse.\(blank.rawValue)")
    }

    @ViewBuilder
    private var kindItems: some View {
        choice("Anything", isOn: filter.kindWords(style) == nil) {
            $0.guessed = []
            $0.quick.remove(.liked)
        }
        if choices.liked > 0 || filter.quick.contains(.liked) {
            choice(QuickFilter.liked.title(style), count: choices.liked, isOn: filter.quick.contains(.liked)) { $0.toggle(.filter(.liked)) }
        }
        let offered = kinds.factNames(in: library.categoryTree).filter { (choices.facts[$0]?.all ?? 0) > 0 || filter.guessed.contains($0) }
        let own = offered.filter { !RecipeTags.isFactName($0) }
        Section { ForEach(offered.filter { ["Vegetarian", "Vegan"].contains($0) }, id: \.self) { factItem($0) } }
        Section("Main Ingredient") { ForEach(offered.filter { RecipeTags.isFactName($0) && !["Vegetarian", "Vegan"].contains($0) }, id: \.self) { factItem($0) } }
        if !own.isEmpty { Section("More") { ForEach(own, id: \.self) { factItem($0) } } }
    }

    private func factItem(_ name: String) -> some View {
        let count = choices.facts[name] ?? .init()
        return choice(name, count: count.all, guessed: count.guessed, isOn: filter.guessed.contains(name)) { $0.toggleFact(name) }
    }

    @ViewBuilder
    private var mealItems: some View {
        let shelf = filter.shelf(in: library.categoryTree, kinds: kinds)
        choice("Any Meal", isOn: shelf == nil) { $0.scope = .all }
        Section {
            ForEach(kinds.shelves(in: library.categoryTree)) { node in
                let sections = CategoryTree.descendants(of: node).filter { count(of: $0) > 0 || shelf == $0.path }
                if sections.isEmpty {
                    if count(of: node) > 0 || shelf == node.path { shelfItem(node, title: node.name, chosen: shelf) }
                } else {
                    Menu(node.name) {
                        shelfItem(node, title: "All of \(node.name)", chosen: shelf)
                        Section {
                            ForEach(sections) { section in
                                shelfItem(section, title: CategoryTree.components(section.path).dropFirst().joined(separator: " › "), chosen: shelf)
                            }
                        }
                    }
                }
            }
        }
    }

    private func count(of node: CategoryNode) -> Int { choices.shelves[node.path.lowercased()] ?? 0 }

    private func shelfItem(_ node: CategoryNode, title: String, chosen: String?) -> some View {
        choice(title, count: count(of: node), isOn: chosen?.caseInsensitiveCompare(node.path) == .orderedSame) { $0.scope = .category(node.path) }
    }

    @ViewBuilder
    private var timeItems: some View {
        choice("Any Time", isOn: !filter.limitsTime) { $0.maxMinutes = HomeFilter.timeLimit }
        Section {
            ForEach(BrowseChoices.times, id: \.self) { limit in
                if (choices.times[limit] ?? 0) > 0 || filter.maxMinutes == limit {
                    choice(HomeFilter.timeWords(limit).capitalizedFirst, count: choices.times[limit] ?? 0, isOn: filter.maxMinutes == limit) { $0.maxMinutes = limit }
                }
            }
        }
    }

    private func choice(_ title: String, count: Int? = nil, guessed: Int = 0, isOn: Bool, apply: @escaping (inout HomeFilter) -> Void) -> some View {
        Toggle(isOn: Binding(get: { isOn }, set: { _ in change(apply) })) {
            Text(title)
            if let count { Text(guessed > 0 ? "\(RecipesHomeView.countText(count)), \(guessed) guessed" : RecipesHomeView.countText(count)) }
        }
    }

    private func change(_ apply: (inout HomeFilter) -> Void) {
        withAnimation(reduceMotion ? Motion.reduced : Motion.turn) { apply(&filter) }
    }

    private func isSet(_ blank: Blank) -> Bool {
        switch blank {
        case .kind: filter.kindWords(style) != nil
        case .meal: filter.shelf(in: library.categoryTree, kinds: kinds) != nil
        case .time: filter.limitsTime
        }
    }

    private func words(_ blank: Blank) -> String {
        switch blank {
        case .kind: filter.kindWords(style) ?? "anything"
        case .meal: filter.shelf(in: library.categoryTree, kinds: kinds).map(HomeFilter.shelfWords) ?? "any meal"
        case .time: filter.limitsTime ? HomeFilter.timeWords(filter.maxMinutes) : "any time"
        }
    }
}

private extension BrowseSentence.Blank {
    var title: String {
        switch self {
        case .kind: "Kind"
        case .meal: "Meal"
        case .time: "Time"
        }
    }
}

extension CategoryTree {
    static func descendants(of node: CategoryNode) -> [CategoryNode] { node.children.flatMap { [$0] + descendants(of: $0) } }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

/// A word to pick, on a dotted line until it's been picked.
private struct SentenceBlank: View {
    let text: String
    let isSet: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(text).appFont(.title, weight: .semibold).multilineTextAlignment(.leading)
            Image(systemName: "chevron.down").appFont(.caption, weight: .bold)
        }
        .foregroundStyle(.tint)
        .padding(.bottom, 4)
        .overlay(alignment: .bottom) {
            Underline().stroke(.tint, style: StrokeStyle(lineWidth: 2.5, lineCap: .round, dash: isSet ? [] : [0.01, 5])).frame(height: 2.5)
        }
        .contentShape(Rectangle().inset(by: -4))
    }
}

private struct Underline: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX + 1, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX - 1, y: rect.midY))
        }
    }
}

private struct SentenceBreak: LayoutValueKey {
    static let defaultValue = false
}

/// Sets the sentence on one line where it fits, otherwise on its own lines, wrapping a blank whole when it runs over.
private struct SentenceLayout: Layout {
    var wordSpacing: CGFloat = 8
    var leading: CGFloat = 4

    private struct Line {
        var items: [(index: Int, x: CGFloat, size: CGSize, baseline: CGFloat)] = []
        var width: CGFloat = 0
        var ascent: CGFloat { items.map(\.baseline).max() ?? 0 }
        var height: CGFloat { ascent + (items.map { $0.size.height - $0.baseline }.max() ?? 0) }
    }

    private func lines(_ width: CGFloat, _ subviews: Subviews) -> [Line] {
        let natural = subviews.filter { !$0[SentenceBreak.self] }.map { $0.sizeThatFits(.unspecified).width + wordSpacing }.reduce(-wordSpacing, +)
        let breaks = natural > width
        var lines = [Line()]
        for index in subviews.indices {
            if subviews[index][SentenceBreak.self] {
                if breaks, !lines[lines.count - 1].items.isEmpty { lines.append(Line()) }
                continue
            }
            let proposal = ProposedViewSize(width: width, height: nil)
            let size = subviews[index].sizeThatFits(.unspecified).width > width ? subviews[index].sizeThatFits(proposal) : subviews[index].sizeThatFits(.unspecified)
            var x = lines[lines.count - 1].items.isEmpty ? 0 : lines[lines.count - 1].width + wordSpacing
            if x > 0, x + size.width > width {
                lines.append(Line())
                x = 0
            }
            let baseline = subviews[index].dimensions(in: ProposedViewSize(size))[.firstTextBaseline]
            lines[lines.count - 1].items.append((index, x, size, baseline))
            lines[lines.count - 1].width = x + size.width
        }
        return lines
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let lines = lines(proposal.width ?? .infinity, subviews)
        return CGSize(width: lines.map(\.width).max() ?? 0, height: lines.map(\.height).reduce(0, +) + leading * CGFloat(lines.count - 1))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for line in lines(bounds.width, subviews) {
            for item in line.items {
                subviews[item.index].place(at: CGPoint(x: bounds.minX + item.x, y: y + line.ascent - item.baseline), proposal: ProposedViewSize(item.size))
            }
            y += line.height + leading
        }
        for index in subviews.indices where subviews[index][SentenceBreak.self] { subviews[index].place(at: bounds.origin, proposal: .zero) }
    }
}
