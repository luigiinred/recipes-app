import RecipeKit
import SwiftUI

/// What's waiting to be cooked. Each has one button that gives it the next open night.
struct PlanUpNext: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.appAccent) private var accent
    @Environment(\.appearance) private var appearance
    @Environment(\.dynamicTypeSize) private var typeSize
    /// A list down the page's side, rather than a row under the days.
    let isColumn: Bool
    /// Every button goes under its words, so rows match where only some would fit beside them.
    var isNarrow = false
    let margin: CGFloat
    /// Where the buttons send a dish, and what they call it.
    let next: (day: Date, name: String)
    let choices: [(day: Date, name: String)]
    let editor: PlanEditor
    let open: (UUID) -> Void
    let openNote: (UpNextNote) -> Void
    let add: () -> Void
    @Binding var dragging: BoardCard?
    @Binding var target: String?
    @State private var showsAll = false

    static let targetID = "upNext"

    private var isList: Bool { isColumn || showsAll || typeSize.isAccessibilitySize }

    var body: some View {
        let queue = library.upNext
        VStack(alignment: .leading, spacing: KitchenSpace.heading) {
            SectionHeader(title: HomeSection.upNext.title, accessory: isColumn || typeSize.isAccessibilitySize || queue.count < 3 ? nil : .init(
                title: showsAll ? "Show Less" : "View All", symbol: "chevron.down", turned: showsAll, accessibilityLabel: showsAll ? "Show Less of Up Next" : "View All of Up Next"
            ) { withAnimation(Motion.turn) { showsAll.toggle() } })
                .padding(.horizontal, margin)
            if isList || queue.isEmpty {
                LazyVStack(spacing: 0) {
                    ForEach(Array(queue.enumerated()), id: \.element.id) { index, item in
                        row(item)
                            .slidesIn(once: "plan.upNext.\(item.id)")
                            .overlay(alignment: .top) { landing(index, isVertical: false) }
                            .dropDestination(for: BoardCard.self) { cards, _ in editor.drop(cards, inUpNextAt: index) } isTargeted: { aim(index, $0) }
                            .transition(.asymmetric(insertion: .identity, removal: .opacity))
                    }
                    addRow(isEmpty: queue.isEmpty).slidesIn(once: "plan.upNext.add")
                }
                .padding(.horizontal, margin)
                .padding(.vertical, -8)
            } else {
                ScrollView(.horizontal) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(Array(queue.enumerated()), id: \.element.id) { index, item in
                            card(item)
                                .lands(once: "plan.upNext.\(item.id)", tilt: -3)
                                .overlay(alignment: .leading) { landing(index, isVertical: true) }
                                .dropDestination(for: BoardCard.self) { cards, _ in editor.drop(cards, inUpNextAt: index) } isTargeted: { aim(index, $0) }
                        }
                        addCard.lands(once: "plan.upNext.add", tilt: -3)
                    }
                    .padding(.horizontal, margin)
                }
                .scrollIndicators(.hidden)
                .scrollClipDisabled()
            }
        }
        .padding(.vertical, 8)
        .background(accent.opacity(target == Self.targetID ? 0.1 : 0), in: RoundedRectangle(cornerRadius: isColumn ? Radius.page : 0, style: .continuous))
        .padding(.vertical, -8)
        .contentShape(Rectangle())
        .dropDestination(for: BoardCard.self) { cards, _ in editor.drop(cards, inUpNextAt: nil) } isTargeted: { set(Self.targetID, $0) }
        .animation(Motion.turn, value: queue.map(\.id))
        .animation(Motion.turn, value: target)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("board.upNext")
    }

    private func set(_ id: String, _ isOn: Bool) { target = isOn ? id : target == id ? nil : target }
    private func aim(_ index: Int, _ isOn: Bool) { set("\(Self.targetID)/\(index)", isOn) }

    @ViewBuilder
    private func landing(_ index: Int, isVertical: Bool) -> some View {
        if target == "\(Self.targetID)/\(index)" {
            Capsule().fill(accent).frame(width: isVertical ? 3 : nil, height: isVertical ? 150 : 3).offset(x: isVertical ? -7 : 0)
        }
    }

    // MARK: Pieces

    private func row(_ item: UpNextItem) -> some View {
        let isLarge = typeSize.isAccessibilitySize
        return opener(item) {
            HStack(alignment: .top, spacing: 14) {
                picture(item)
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                    .zoomSource(recipe(item), cornerRadius: Radius.small)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.title).appFont(.body, weight: .semibold).lineLimit(isLarge ? 4 : isNarrow ? 3 : 2)
                    let words = Text(detail(item) ?? " ").appFont(.subheadline).foregroundStyle(.secondary)
                    if isLarge {
                        words.padding(.bottom, 60)
                    } else if isNarrow {
                        words.padding(.bottom, 46)
                    } else {
                        // Keeps the words clear of the button laid over the row's foot.
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) { words.fixedSize(); Spacer(minLength: 0); planLabel.hidden() }.frame(minHeight: 44)
                            words.padding(.bottom, 46)
                        }
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        // Over the row rather than in it, as one button can't hold another.
        .overlay(alignment: isLarge ? .bottomLeading : .bottomTrailing) {
            planButton(item) { $0.background(.well, in: Capsule()) }.padding(.leading, isLarge ? 86 : 0).padding(.bottom, 8)
        }
    }

    private func card(_ item: UpNextItem) -> some View {
        opener(item) {
            VStack(alignment: .leading, spacing: 2) {
                picture(item)
                    .frame(width: 172, height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                    .zoomSource(recipe(item), cornerRadius: Radius.medium)
                    .padding(.bottom, 6)
                Text(item.title).appFont(.subheadline, weight: .bold).lineLimit(2).foregroundStyle(.primary)
                if let detail = detail(item) { Text(detail).appFont(.footnote).foregroundStyle(.secondary) }
            }
            .multilineTextAlignment(.leading)
            .frame(width: 172, alignment: .leading)
            .contentShape(Rectangle())
        }
        .overlay(alignment: .topTrailing) {
            planButton(item) { $0.background(.regularMaterial, in: Capsule()).shadow(color: .black.opacity(0.18), radius: 4, y: 1) }
                .frame(width: 172, height: 150, alignment: .bottomTrailing)
                .padding(.trailing, -4)
                .offset(x: -8, y: -4)
        }
    }

    private func opener(_ item: UpNextItem, @ViewBuilder label: () -> some View) -> some View {
        Button { if case .note(let note) = item { openNote(note) } else { open(item.id) } } label: { label() }
            .buttonStyle(.plain)
            .accessibilityIdentifier("board.card.\(item.title)")
            .accessibilityAction(named: "Remove from Up Next") { editor.remove(item) }
            .movable(card(for: item), dragging: $dragging) { PlanDragPreview(title: item.title, recipe: recipe(item)).dragPreviewEnvironment(library, accent: accent, appearance: appearance) }
            .contextMenu { menu(item) }
    }

    private func planButton(_ item: UpNextItem, _ backing: (AnyView) -> some View) -> some View {
        Button { editor.plan(item, on: next.day) } label: {
            backing(AnyView(planLabel))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(dragging == card(for: item) ? 0 : 1)
        .accessibilityLabel("Plan \(item.title) for \(next.day.formatted(.dateTime.weekday(.wide).month(.wide).day()))")
        .accessibilityInputLabels([next.name, "Plan \(item.title)"])
        .accessibilityIdentifier("board.plan.\(item.title)")
    }

    private var planLabel: some View {
        Label { Text(next.name) } icon: { Image(systemName: "plus").foregroundStyle(accent) }
            .labelStyle(.titleAndIcon)
            .appFont(.subheadline, weight: .bold)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
    }

    @ViewBuilder
    private func menu(_ item: UpNextItem) -> some View {
        Menu("Plan for", systemImage: "calendar.badge.plus") {
            ForEach(choices, id: \.day) { choice in Button(choice.name) { editor.plan(item, on: choice.day) } }
        }
        switch item {
        case .recipe(let recipe): Button("Made It", systemImage: "checkmark.circle") { KitchenPlanner(library: library, cook: editor.cook).madeIt(recipe) }
        case .note(let note): Button("Make It an Idea", systemImage: "lightbulb") { Task { await library.makeIdea(from: note) } }
        }
        Divider()
        Button("Remove from Up Next", systemImage: "minus.circle", role: .destructive) { editor.remove(item) }
    }

    private func card(for item: UpNextItem) -> BoardCard { recipe(item) == nil ? .note(item.id) : .recipe(item.id) }
    private func recipe(_ item: UpNextItem) -> Recipe? { if case .recipe(let recipe) = item { recipe } else { nil } }
    private func detail(_ item: UpNextItem) -> String? { recipe(item).map { $0.totalMinutes.map(NextMeal.duration) } ?? "No recipe yet" }

    @ViewBuilder
    private func picture(_ item: UpNextItem) -> some View {
        if let recipe = recipe(item) { RecipeImageView(recipe: recipe) } else { PaperPicture(food: FoodMatcher.food(named: item.title) ?? .bowl) }
    }

    private func addRow(isEmpty: Bool) -> some View {
        Button(action: add) {
            HStack(spacing: 14) {
                plus.frame(width: 72, height: 72).clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Add to Up Next").appFont(.body, weight: .semibold)
                    if isEmpty { Text("Recipes you want to cook soon").appFont(.subheadline).foregroundStyle(.secondary) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(.vertical, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("board.add.upNext")
    }

    private var addCard: some View {
        Button(action: add) {
            plus.frame(width: 84, height: 150).clipShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Add to Up Next")
        .accessibilityIdentifier("board.add.upNext")
    }

    private var plus: some View {
        Rectangle().fill(.well).overlay { Image(systemName: "plus").appFont(.title3, weight: .semibold).foregroundStyle(accent) }
    }
}

struct PlanDragPreview: View {
    let title: String
    let recipe: Recipe?

    var body: some View {
        ShortRow(title: title) {
            if let recipe { RecipeImageView(recipe: recipe) } else { PaperPicture(food: FoodMatcher.food(named: title) ?? .bowl) }
        }
        .padding(.horizontal, 8)
    }
}

extension View {
    @ViewBuilder
    func zoomSource(_ recipe: Recipe?, cornerRadius: CGFloat) -> some View {
        if let recipe { recipeZoomSource(recipe.id, in: "board", cornerRadius: cornerRadius) } else { self }
    }
}
