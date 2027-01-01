import RecipeKit
import SwiftUI

/// How a planned meal is drawn: its food on its paper, or a typed meal's first letter when its words name no food.
struct MealLook {
    let title: String
    let food: Food?
    let minutes: Int?

    @MainActor private static var foods: [UUID: (updated: Date, food: Food)] = [:]

    @MainActor
    init(_ entry: MealPlanEntry, recipe: Recipe?) {
        title = entry.title
        minutes = recipe?.totalMinutes
        guard let recipe else {
            food = FoodMatcher.food(named: entry.title)
            return
        }
        if let known = Self.foods[recipe.id], known.updated == recipe.updatedAt {
            food = known.food
        } else {
            let match = FoodMatcher.match(recipe)
            Self.foods[recipe.id] = (recipe.updatedAt, match)
            food = match
        }
    }

    var paper: Paper { food?.paper ?? .oat }
    var initial: String { title.first { $0.isLetter || $0.isNumber }.map { $0.uppercased() } ?? "?" }
}

/// A planned meal as a piece of paper as long as it takes to cook: its food alone, or a card with its title.
struct MealCapsule: View {
    static let cardRadius: CGFloat = 26

    let look: MealLook
    var width: CGFloat = 44
    var height: CGFloat = 44
    /// The words on a card. Nil draws a capsule.
    var caption: String?
    /// A quieter line at a card's foot, such as how long it takes.
    var detail: String?
    var captionStyle: Font.TextStyle = .footnote

    var body: some View {
        if let caption {
            VStack(alignment: .leading, spacing: 2) {
                mark(40).frame(width: 40, height: 40)
                ViewThatFits(in: .horizontal) {
                    words(caption, captionStyle)
                    words(caption, .caption2)
                }
                if let detail { Text(detail).appFont(captionStyle).lineLimit(1).minimumScaleFactor(0.8) }
            }
            .foregroundStyle(look.paper.label)
            .padding(.horizontal, 7)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(look.paper.fill, in: shape)
            .contentShape(shape)
            .contentShape(.dragPreview, shape)
        } else {
            Capsule().fill(look.paper.fill)
                .overlay(alignment: .top) { mark(width * 0.9).frame(width: width * 0.9, height: width * 0.9).padding(.top, width * 0.05) }
                .clipShape(Capsule())
                .frame(width: width, height: height)
                .contentShape(Capsule())
                .contentShape(.dragPreview, Capsule())
        }
    }

    /// Fits only where its longest word does, so a narrow card sets smaller type before it breaks a word.
    private func words(_ caption: String, _ style: Font.TextStyle) -> some View {
        let longest = caption.components(separatedBy: CharacterSet(charactersIn: " -")).max { $0.count < $1.count } ?? ""
        return ZStack(alignment: .topLeading) {
            Text(longest).lineLimit(1).hidden()
            Text(caption)
                .minimumScaleFactor(0.8)
                .multilineTextAlignment(.leading)
                .frame(idealWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .appFont(style, weight: .bold)
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: Self.cardRadius, style: .continuous) }

    @ViewBuilder
    private func mark(_ size: CGFloat) -> some View {
        if let food = look.food {
            FoodArt(food, size: size)
        } else {
            Text(look.initial).appFont(.headline, weight: .bold).foregroundStyle(look.paper.label)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
}

/// The strip of paper that joins a meal to its leftovers, from the middle of one piece to the middle of the next.
struct JoinStrip: Shape {
    var startY: CGFloat
    var endY: CGFloat
    var thickness: CGFloat = 20

    var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(startY, endY) }
        set { (startY, endY) = (newValue.first, newValue.second) }
    }

    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.minX, y: startY))
            path.addLine(to: CGPoint(x: rect.maxX, y: endY))
        }
        .strokedPath(StrokeStyle(lineWidth: thickness))
    }
}

/// A planned meal as a line: its food, title, and when and how long.
struct PlanMealRow: View {
    @Environment(\.dynamicTypeSize) private var typeSize
    let look: MealLook
    let meal: Meal
    var note: String?

    private var detail: String {
        [meal.title, note ?? look.minutes.map(RecipeDetailView.duration)].compactMap { $0 }.joined(separator: " · ")
    }

    var body: some View {
        HStack(spacing: 12) {
            MealCapsule(look: look)
            VStack(alignment: .leading, spacing: 1) {
                Text(look.title).appFont(.body, weight: .semibold).lineLimit(typeSize.isAccessibilitySize ? 4 : 2)
                Text(detail).appFont(.subheadline).foregroundStyle(.secondary).lineLimit(typeSize.isAccessibilitySize ? 3 : 2)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .frame(minHeight: 60)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
