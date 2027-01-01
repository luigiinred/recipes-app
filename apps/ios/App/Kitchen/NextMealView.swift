import RecipeKit
import SwiftUI

/// One page of the Kitchen's top in its dish's own color, or the same as a card. What it says, does and looks like comes from outside.
struct NextMealView: View {
    enum Style: Equatable {
        /// Photo above the words.
        case tall
        /// Photo on the leading side, words beside it.
        case wide(height: CGFloat)
        /// Fills a side of its own, next to the page.
        case side(height: CGFloat)
        case card
    }

    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var timers: TimerCenter
    @EnvironmentObject private var router: AppRouter
    @Environment(HomeBrowsing.self) private var browsing
    @Environment(\.kitchenActions) private var actions
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let dish: KitchenDish
    let look: DishLook
    let style: Style
    let now: Date
    /// Bars and the sides the page keeps clear of.
    var insets = EdgeInsets()
    var margin: CGFloat = 20
    var room: BandRoom?

    private var motion: Animation { reduceMotion ? Motion.reduced : Motion.settle }
    private var isLarge: Bool { typeSize.isAccessibilitySize }

    var body: some View {
        Group {
            if style == .card { card } else { band }
        }
        .foregroundStyle(look.label)
        .animation(motion, value: dish.id)
        .sensoryFeedback(.selection, trigger: dish.meal) { (old: Meal?, new: Meal?) in old != nil && new != nil }
        .sensoryFeedback(.selection, trigger: dish.ideaID) { (old: UUID?, new: UUID?) in old != nil && new != nil }
        .sensoryFeedback(.impact(weight: .medium), trigger: dish.plannedID) { (_: String?, new: String?) in new != nil }
    }

    private var band: some View {
        KitchenBand(style: style, look: look, insets: insets, margin: margin, room: room) { words } photo: {
            if let recipe = dish.recipe { RecipeImageView(recipe: recipe).recipeZoomSource(recipe.id, in: "next", cornerRadius: 0) }
        } open: { open() }
    }

    // MARK: Words

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            if !dish.tabs.isEmpty {
                MealTabs(meals: dish.tabs, chosen: dish.meal, mark: look.quietButton) { meal in withAnimation(motion) { browsing.kitchenMeal = meal } }
            } else if let label = dish.label {
                Text(label).appFont(.subheadline, weight: .bold)
            }
            Button(action: open) {
                VStack(alignment: .leading, spacing: 2) {
                    DishTitle(dish.title, isCompact: style.isShort)
                    if let second = dish.second {
                        Text(second).appFont(dish.secondLeads ? .title3 : .body, weight: .bold).lineLimit(isLarge ? nil : 2)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!dish.opens)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(dish.recipe == nil ? "" : "Opens the recipe")
            .padding(.top, 2)
            if let line = dish.line {
                Text(line).appFont(.body).fixedSize(horizontal: false, vertical: true).padding(.top, 4)
            }
            if dish.showsTimer, let timer = timers.timers.filter({ $0.endsAt > now }).min(by: { $0.endsAt < $1.endsAt }) {
                TimerWedge(timer: timer, fixedNow: fixedNow).padding(.top, 8)
            }
            if let recipe = dish.shopsFor, let line = ShoppingLine(recipe, groceries: library.groceries) {
                shopping(line, recipe)
            }
            buttons.padding(.top, 16)
        }
        .frame(maxWidth: style.isWide ? 520 : .infinity, alignment: .leading)
        .contentTransition(.opacity)
    }

    @Environment(\.referenceDate) private var fixedNow

    private func shopping(_ line: ShoppingLine, _ recipe: Recipe) -> some View {
        Button {
            if line.isOnList { router.destination = .groceries } else { actions.show(.groceries(recipe)) }
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "checklist")
                Text(line.text).multilineTextAlignment(.leading)
                Image(systemName: "chevron.right").appFont(.caption, weight: .semibold)
            }
            .appFont(.subheadline, weight: .semibold)
            .frame(minHeight: 32)
            .contentShape(Rectangle().inset(by: -6))
        }
        .buttonStyle(.plain)
        .padding(.top, 2)
    }

    private var buttons: some View {
        let layout = isLarge ? AnyLayout(VStackLayout(spacing: 10)) : AnyLayout(HStackLayout(spacing: 10))
        return layout {
            if let main = dish.main { control(main) { BandButton(title: main.title, symbol: main.symbol, look: look, isMain: true) } }
            if let other = dish.other { control(other) { BandButton(title: other.title, symbol: other.symbol, look: look, isMain: false) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func control(_ action: KitchenDish.Action, @ViewBuilder label: () -> some View) -> some View {
        switch action.kind {
        case .run(let run): Button(action: run, label: label).buttonStyle(PressStyle()).accessibilityLabel(action.title).accessibilityHint(action.hint)
        case .menu(let target): PlanMenu(target: target, label: label).buttonStyle(.plain).accessibilityLabel(action.title)
        }
    }

    private func open() {
        if let recipe = dish.recipe { actions.open(recipe.id) } else if let entry = dish.entry { actions.openEntry(entry) }
    }

    // MARK: Card

    private var card: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(dish.cardLine).appFont(.subheadline, weight: .bold)
            HStack(spacing: 14) {
                Button(action: open) {
                    HStack(spacing: 14) {
                        Group {
                            if let food = look.food { PaperPicture(food: food, angle: look.tilt) } else if let recipe = dish.recipe { RecipeImageView(recipe: recipe) }
                        }
                        .frame(width: 72, height: 72)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                        .id(dish.id)
                        Text(dish.dishName)
                            .appFont(.title3, weight: .heavy)
                            .lineLimit(isLarge ? nil : 3)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!dish.opens)
                if let action = dish.main ?? dish.other {
                    control(action) {
                        Image(systemName: action.symbol ?? "ellipsis")
                            .appFont(.title3, weight: .semibold)
                            .foregroundStyle(look.onButton)
                            .frame(width: 50, height: 50)
                            .background(look.button, in: Circle())
                    }
                }
            }
        }
        .padding(16)
        .background(look.band, in: RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
    }
}

extension NextMealView.Style {
    var isSide: Bool { if case .side = self { true } else { false } }
    var isWide: Bool { if case .wide = self { true } else { false } }
    var isShort: Bool { if case .side(let height) = self { height < 500 } else { false } }
}

struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.opacity(configuration.isPressed ? 0.72 : 1).animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}

private struct ShoppingLine {
    let text: String
    let isOnList: Bool

    /// Nil with nothing to shop for, or when it's all checked off.
    init?(_ recipe: Recipe, groceries: [GroceryItem]) {
        guard !recipe.ingredients.isEmpty else { return nil }
        let linked = groceries.filter { $0.recipeID == recipe.id }
        let left = linked.count { !$0.isChecked }
        if linked.isEmpty {
            text = "Add ingredients to Groceries"
            isOnList = false
        } else if left > 0 {
            text = "\(left) \(left == 1 ? "ingredient" : "ingredients") on your list"
            isOnList = true
        } else {
            return nil
        }
    }
}

// MARK: - Pieces

/// The dish's name as large as fits two lines, then smaller on three.
struct DishTitle: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let isCompact: Bool

    init(_ title: String, isCompact: Bool = false) {
        self.title = title
        self.isCompact = isCompact
    }

    var body: some View {
        if typeSize.isAccessibilitySize {
            Text(title).displayTitle().multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
        } else if isCompact {
            smaller
        } else {
            TwoLineLimit {
                ViewThatFits(in: .vertical) {
                    Text(title).displayTitle().multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                    smaller
                }
                Text("X\nX").displayTitle().hidden().accessibilityHidden(true)
            }
        }
    }

    private var smaller: some View {
        Text(title).appFont(.title, weight: .heavy).tracking(-0.3).lineLimit(3).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }
}

/// Offers its first view only the height of its second, so what fits is chosen by lines rather than by points.
private struct TwoLineLimit: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews[0].sizeThatFits(ProposedViewSize(width: proposal.width, height: limit(subviews)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews[0].place(at: bounds.origin, proposal: ProposedViewSize(width: bounds.width, height: limit(subviews)))
        subviews[1].place(at: bounds.origin, proposal: .unspecified)
    }

    private func limit(_ subviews: Subviews) -> CGFloat { subviews[1].sizeThatFits(.unspecified).height + 1 }
}

/// Today's meals still to come, one tab each.
private struct MealTabs: View {
    let meals: [Meal]
    let chosen: Meal?
    let mark: Color
    let choose: (Meal) -> Void

    var body: some View {
        FlowLayout(spacing: 2) {
            ForEach(meals, id: \.self) { meal in
                Button { choose(meal) } label: {
                    Text(meal.title)
                        .appFont(.subheadline, weight: .bold)
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(meal == chosen ? mark : .clear, in: Capsule())
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(meal == chosen ? .isSelected : [])
            }
        }
        .padding(.leading, -12)
        .padding(.vertical, -6)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Meal")
    }
}

/// The soonest timer: what's left of it as a wedge, and as a time.
private struct TimerWedge: View {
    let timer: CookTimer
    let fixedNow: Date?

    var body: some View {
        if let fixedNow { wedge(at: fixedNow) } else { TimelineView(.periodic(from: .now, by: 1)) { wedge(at: $0.date) } }
    }

    private func wedge(at now: Date) -> some View {
        let left = timer.remaining(at: now)
        return HStack(spacing: 12) {
            Wedge(fraction: timer.duration > 0 ? Double(left) / Double(timer.duration) : 0)
                .frame(width: 40, height: 40)
                .background(.white.opacity(0.25), in: Circle())
            Text(formatTimer(left)).appFont(.title2, weight: .heavy).monospacedDigit().contentTransition(.numericText(countsDown: true))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Timer, \(timer.label)")
        .accessibilityValue(Duration.seconds(left).formatted(.units(allowed: [.hours, .minutes, .seconds], width: .wide)))
    }

    private struct Wedge: Shape {
        let fraction: Double

        func path(in rect: CGRect) -> Path {
            Path { path in
                let center = CGPoint(x: rect.midX, y: rect.midY)
                path.move(to: center)
                path.addArc(center: center, radius: rect.width / 2, startAngle: .degrees(-90), endAngle: .degrees(-90 + 360 * min(max(fraction, 0), 1)), clockwise: false)
                path.closeSubpath()
            }
        }
    }
}
