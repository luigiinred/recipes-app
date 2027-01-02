import RecipeKit
import SwiftUI

/// The dates beside their cards, or over them at the largest text.
struct PlanDayRow<Content: View>: View {
    @Environment(\.appAccent) private var accent
    @Environment(\.dynamicTypeSize) private var typeSize
    @ScaledMetric(relativeTo: .title2) private var railWidth: CGFloat = 54
    let id: String
    let days: [Date]
    let isFolded: Bool
    let isToday: Bool
    var isTargeted = false
    /// Nil where the card itself adds, or stands for several days.
    var add: (() -> Void)?
    @ViewBuilder let content: Content

    private func weekday(_ day: Date) -> String { day.formatted(.dateTime.weekday(.abbreviated)) }

    private var spoken: String {
        let wide = days.map { $0.formatted(.dateTime.weekday(.wide).month().day()) }
        guard days.count > 1, let first = wide.first, let last = wide.last else { return (isToday ? "Today, " : "") + (wide.first ?? "") }
        return isFolded ? "\(first) to \(last)" : wide.formatted(.list(type: .and))
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(header).appFont(.headline).foregroundStyle(isToday ? AnyShapeStyle(accent) : AnyShapeStyle(.primary))
                            .accessibilityLabel(spoken).accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 8)
                        addButton
                    }
                    .rises(once: "plan.date.\(id)")
                    content
                }
            } else {
                HStack(alignment: .top, spacing: 8) {
                    rail.frame(width: railWidth).rises(once: "plan.date.\(id)")
                    content.frame(maxWidth: .infinity)
                }
            }
        }
        .padding(6)
        .background(accent.opacity(isTargeted ? 0.16 : 0), in: RoundedRectangle(cornerRadius: Radius.page, style: .continuous))
        .padding(-6)
        .contentShape(Rectangle())
        .animation(Motion.turn, value: isTargeted)
        .accessibilityElement(children: .contain)
    }

    private var header: String {
        guard days.count > 1, let first = days.first, let last = days.last else { return days.first?.formatted(.dateTime.weekday(.wide).day()) ?? "" }
        return "\(first.formatted(.dateTime.weekday(.abbreviated).day())) – \(last.formatted(.dateTime.weekday(.abbreviated).day()))"
    }

    private var rail: some View {
        VStack(spacing: 10) {
            if isFolded, let first = days.first, let last = days.last {
                date(weekday(first), "\(first.formatted(.dateTime.day()))–\(last.formatted(.dateTime.day()))")
            } else {
                ForEach(days, id: \.self) { date(weekday($0), $0.formatted(.dateTime.day())) }
            }
            addButton.padding(.top, -6)
        }
        .padding(.top, 2)
    }

    private func date(_ weekday: String, _ number: String) -> some View {
        VStack(spacing: 0) {
            Text(weekday).appFont(.footnote, weight: .semibold).foregroundStyle(isToday ? AnyShapeStyle(accent) : AnyShapeStyle(.secondary))
            Text(number).appFont(.title2, weight: .heavy).tracking(-0.5).foregroundStyle(isToday ? AnyShapeStyle(accent) : AnyShapeStyle(.primary))
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .accessibilityElement()
        .accessibilityLabel(spoken)
        .accessibilityAddTraits(.isHeader)
        .accessibilityHidden(number != days.first?.formatted(.dateTime.day()) && !isFolded)
    }

    @ViewBuilder
    private var addButton: some View {
        if let add, let day = days.first {
            Button(action: add) {
                Image(systemName: "plus").appFont(.subheadline, weight: .semibold).foregroundStyle(.secondary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Add to \(day.formatted(.dateTime.weekday(.wide)))")
            .accessibilityIdentifier("board.add.\(DayKey.string(from: day))")
        }
    }
}

/// A planned dish: its photo carried on under its name, or its food on paper.
struct PlanDishCard: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var typeSize
    private let palette = RecipePalette()
    let entry: MealPlanEntry
    let recipe: Recipe?
    /// Whether a circle to check it off sits on its corner.
    var hasMark = false
    let detail: String
    let height: CGFloat
    @State private var wordsHeight: CGFloat = 0
    /// Working out a color publishes nothing, so it needs its own nudge.
    @State private var colorsLoaded = 0

    var body: some View {
        let _ = colorsLoaded
        let look = DishLook(KitchenDish(title: entry.title, recipe: recipe, entry: entry, dishName: entry.title), library: library, palette: palette, scheme: scheme)
        VStack(alignment: .leading, spacing: 3) {
            Text(recipe?.title ?? entry.title).appFont(.title3, weight: .heavy).lineLimit(typeSize.isAccessibilitySize ? 5 : look.food == nil ? 2 : 3)
            Text(detail).appFont(.subheadline, weight: .semibold).lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
        }
        .foregroundStyle(look.label)
        .multilineTextAlignment(.leading)
        .padding(.leading, 18)
        .padding(.trailing, look.food == nil ? 16 : 16 + foodSize * 0.9)
        .padding(.bottom, 15)
        .padding(.top, 12)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { wordsHeight = $0 }
        .frame(maxWidth: .infinity, minHeight: look.food == nil ? height : min(height, 128), alignment: .bottomLeading)
        .padding(.top, typeSize.isAccessibilitySize && look.food == nil ? 90 : 0)
        .background { backdrop(look) }
        .clipShape(shape)
        .contentShape(shape)
        .contentShape(.dragPreview, shape)
        .task(id: recipe.map { RecipeColorCache.key(for: $0, in: library) }) {
            guard let recipe, library.hasImage(recipe.id) else { return }
            // Known by now isn't drawn by now, and the card is still being laid out, so only a color that took a while fades in.
            let isKnown = RecipeColorCache.isKnown(recipe, in: library)
            guard await RecipeColorCache.load(for: recipe, in: library) != nil else { return }
            withAnimation(isKnown ? nil : Motion.settle) { colorsLoaded += 1 }
        }
        .accessibilityElement(children: .combine)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Radius.large, style: .continuous) }
    private var foodSize: CGFloat { hasMark ? 76 : 104 }

    @ViewBuilder
    private func backdrop(_ look: DishLook) -> some View {
        if let food = look.food {
            look.band.overlay(alignment: hasMark ? .bottomTrailing : .trailing) {
                FoodArt(food, size: foodSize, angle: look.tilt).padding(.trailing, 12).padding(.bottom, hasMark ? 8 : 0)
            }
            .accessibilityHidden(true)
        } else if let recipe {
            GeometryReader { space in
                PhotoBand(band: look.band, reflection: look.reflection, axis: .vertical, words: max(space.size.height - wordsHeight, 1), grows: false) { RecipeImageView(recipe: recipe) }
            }
            .accessibilityHidden(true)
        }
    }
}

/// Checks a planned meal off. On a photo it gets a dark disc to sit on.
struct MadeItButton: View {
    let title: String
    let isMade: Bool
    var isOnPhoto = false
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            Image(systemName: isMade ? "checkmark.circle.fill" : "circle")
                .appFont(.title2)
                .foregroundStyle(isOnPhoto ? AnyShapeStyle(.white) : isMade ? AnyShapeStyle(Color.green) : AnyShapeStyle(.secondary))
                .contentTransition(.symbolEffect(.replace))
                .frame(width: 36, height: 36)
                .background { if isOnPhoto { Circle().fill(.black.opacity(0.45)) } }
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .help("Made It")
        .accessibilityLabel("Made \(title)")
        .accessibilityAddTraits(isMade ? .isSelected : [])
        .accessibilityIdentifier("board.made.\(title)")
    }
}

/// A day's other meals, a line each under its dish.
struct PlanMealLine: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let meal: String
    let title: String

    var body: some View {
        let arrangement = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
        arrangement {
            Text(meal).foregroundStyle(.secondary)
            Text(title).fontWeight(.semibold).lineLimit(typeSize.isAccessibilitySize ? 3 : 1)
        }
        .appFont(.subheadline)
        .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
        .contentShape(.dragPreview, RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A free day, or several folded into a line.
struct PlanFreeLine: View {
    let title: String
    let isFolded: Bool

    var body: some View {
        HStack(spacing: 8) {
            Text(title).appFont(.callout)
            Spacer(minLength: 0)
            Image(systemName: isFolded ? "chevron.down" : "plus").appFont(isFolded ? .footnote : .headline, weight: .semibold).foregroundStyle(.tint)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, minHeight: 52)
        .background(.well, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
    }

    static func title(_ count: Int, _ meal: Meal) -> String {
        guard count > 1 else { return "Free" }
        let number = NumberFormatter.localizedString(from: count as NSNumber, number: .spellOut)
        return "\(number.prefix(1).uppercased())\(number.dropFirst()) free \(meal == .dinner ? "nights" : "days")"
    }
}

/// The next night with nothing on it: foods set down on paper, and what to do about it.
struct PlanOpenCard: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let title: String
    let hint: String
    let height: CGFloat

    private static let foods: [(food: Food, share: CGFloat, angle: Double)] = [(.farfalle, 1, -9), (.tomato, 0.84, 11), (.basil, 0.8, 24)]

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            if !typeSize.isAccessibilitySize {
                GeometryReader { space in
                    let art = min(height * 0.44, space.size.width / 2.7)
                    HStack(spacing: -art * 0.04) {
                        ForEach(Array(Self.foods.enumerated()), id: \.offset) { order, piece in
                            FoodArt(piece.food, size: art * piece.share, angle: .degrees(piece.angle))
                                .lands(order: order, once: "plan.tonight.\(order)")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .accessibilityHidden(true)
            }
            Text(title).appFont(.title3, weight: .heavy)
            HStack(alignment: .lastTextBaseline, spacing: 12) {
                Text(hint).appFont(.subheadline, weight: .semibold)
                Spacer(minLength: 0)
                Image(systemName: "plus").appFont(.headline).accessibilityHidden(true)
            }
        }
        .foregroundStyle(Paper.sky.label)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 18)
        .padding(.vertical, 15)
        .frame(maxWidth: .infinity, minHeight: typeSize.isAccessibilitySize ? nil : height, alignment: .bottomLeading)
        .background(Paper.sky.fill, in: RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Radius.large, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
