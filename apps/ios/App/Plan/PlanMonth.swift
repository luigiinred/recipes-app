import RecipeKit
import SwiftUI

/// A month of dishes, a photo on each planned day.
struct PlanMonth: View {
    @EnvironmentObject private var library: RecipeLibrary
    @Environment(\.appAccent) private var accent
    let chosen: Date
    let today: Date
    let calendar: Calendar
    let meal: Meal
    let target: String?
    let summary: (Date) -> String
    let choose: (Date) -> Void
    let drop: ([BoardCard], Date) -> Bool
    let aim: (String, Bool) -> Void
    @State private var width: CGFloat = 0

    private var photo: CGFloat { min(max(width / 7 - 14, 28), 52) }

    private var weeks: [[Date]] {
        guard let interval = calendar.dateInterval(of: .month, for: chosen), let first = calendar.dateInterval(of: .weekOfYear, for: interval.start)?.start else { return [] }
        return (0..<6).compactMap { week in
            guard let start = calendar.date(byAdding: .day, value: week * 7, to: first), start < interval.end else { return nil }
            return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
        }
    }

    var body: some View {
        let plan = Dictionary(grouping: library.mealPlan, by: \.day)
        Grid(horizontalSpacing: 2, verticalSpacing: 2) {
            GridRow {
                ForEach(weeks.first ?? [], id: \.self) { day in
                    Text(day, format: .dateTime.weekday(.narrow)).appFont(.footnote, weight: .semibold).foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)
            ForEach(weeks, id: \.first) { week in
                GridRow { ForEach(week, id: \.self) { day in cell(day, plan[DayKey.string(from: day, calendar: calendar)] ?? []) } }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    private func cell(_ day: Date, _ meals: [MealPlanEntry]) -> some View {
        let key = DayKey.string(from: day, calendar: calendar)
        let isToday = calendar.isDate(day, inSameDayAs: today), isChosen = calendar.isDate(day, inSameDayAs: chosen)
        let isInMonth = calendar.isDate(day, equalTo: chosen, toGranularity: .month)
        let dish = PlanAgenda(meals, from: day, through: day, leading: meal, calendar: calendar).rows.first?.dishes.first
        return Button { choose(day) } label: {
            VStack(spacing: 3) {
                Text(day, format: .dateTime.day()).appFont(.subheadline, weight: .bold).monospacedDigit()
                    .foregroundStyle(isToday ? AnyShapeStyle(accent) : isInMonth ? AnyShapeStyle(.primary) : AnyShapeStyle(.secondary))
                Group {
                    if let dish { picture(dish).transition(.planPiece) } else { Color.clear }
                }
                .frame(width: photo, height: photo)
                .opacity(isInMonth ? 1 : 0.5)
            }
            .padding(.vertical, 5)
            .frame(maxWidth: .infinity)
            .background(target == key ? AnyShapeStyle(accent.opacity(0.24)) : isChosen ? AnyShapeStyle(.chosenWell) : AnyShapeStyle(.clear),
                        in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .dropDestination(for: BoardCard.self) { cards, _ in drop(cards, day) } isTargeted: { aim(key, $0) }
        .accessibilityLabel(summary(day))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .accessibilityIdentifier("board.pill.\(key)")
    }

    @ViewBuilder
    private func picture(_ entry: MealPlanEntry) -> some View {
        let recipe = library.recipe(id: entry.recipeID)
        if let recipe, library.hasImage(recipe.id) {
            RecipeImageView(recipe: recipe).frame(width: photo, height: photo).clipShape(Circle())
        } else {
            MealCapsule(look: MealLook(entry, recipe: recipe), width: photo, height: photo)
        }
    }
}
