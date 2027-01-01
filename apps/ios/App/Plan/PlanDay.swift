import RecipeKit
import SwiftUI

/// The chosen day under its week: a heading with a plus, and a line for each meal.
struct PlanDay<Row: View>: View {
    @Environment(\.appAccent) private var accent
    let day: Date
    let meals: [MealPlanEntry]
    /// Side by side where there's room, as under a wide window's week.
    var isWide = false
    let calendar: Calendar
    let add: () -> Void
    @ViewBuilder let row: (MealPlanEntry) -> Row

    private var hint: String {
        #if os(macOS)
        "Nothing planned. Click a space to add a meal, or drag one from Up Next."
        #else
        "Nothing planned. Tap a space to add a meal, or drag one from Up Next."
        #endif
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                SectionHeader(title: day.formatted(.dateTime.weekday(.wide)))
                Button(action: add) {
                    Image(systemName: "plus").appFont(.title3, weight: .semibold)
                        .frame(width: 44, height: 44, alignment: .trailing)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(accent)
                .accessibilityLabel("Add to \(day.formatted(.dateTime.weekday(.wide)))")
                .accessibilityIdentifier("board.add.\(DayKey.string(from: day, calendar: calendar))")
            }
            if meals.isEmpty {
                Text(hint)
                    .appFont(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
            } else if isWide {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: 24)], alignment: .leading, spacing: 0) {
                    ForEach(meals) { row($0) }
                }
            } else {
                ForEach(meals) { entry in
                    row(entry)
                    if entry.id != meals.last?.id { Divider().padding(.leading, 56) }
                }
            }
        }
        .padding(.horizontal, 20)
    }
}

/// The month over a wide window's plan, with arrows either side of a way back to today.
struct PlanBar: View {
    @Environment(\.appAccent) private var accent
    let title: String
    let unit: String
    let isCurrent: Bool
    let today: () -> Void
    let shift: (Int) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Text(title).appFont(.title2, weight: .heavy).foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            if !isCurrent {
                Button("Today", action: today).appFont(.subheadline, weight: .semibold).fixedSize()
                    .frame(minHeight: 44)
            }
            arrow("chevron.left", "Previous \(unit)", -1)
            arrow("chevron.right", "Next \(unit)", 1)
        }
        .buttonStyle(.plain)
        .foregroundStyle(accent)
        .padding(.leading, 20)
        .padding(.trailing, 8)
    }

    private func arrow(_ symbol: String, _ label: String, _ step: Int) -> some View {
        Button { shift(step) } label: {
            Image(systemName: symbol).appFont(.headline).frame(width: 40, height: 44).contentShape(Rectangle())
        }
        .accessibilityLabel(label)
    }
}

/// Up Next's first three, small enough to sit in its closed bar. Each can be dragged straight onto the plan.
struct UpNextPeek<Thumb: View>: View {
    let items: [UpNextItem]
    @ViewBuilder let thumb: (UpNextItem) -> Thumb

    var body: some View {
        HStack(spacing: 8) {
            ForEach(items.prefix(3)) { item in
                thumb(item)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }
}

extension RecipeLibrary {
    private func dayAfter(_ entry: MealPlanEntry, _ calendar: Calendar) -> Date? {
        DayKey.date(from: entry.day, calendar: calendar).flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
    }

    func hasLeftovers(of entry: MealPlanEntry, calendar: Calendar) -> Bool {
        guard let key = dayAfter(entry, calendar).map({ DayKey.string(from: $0, calendar: calendar) }) else { return false }
        return mealPlan.contains { $0.day == key && $0.meal == entry.meal && $0.recipeID == entry.recipeID }
    }

    /// Plans what's left of a meal for the next day, as an entry of its own.
    func planLeftovers(of entry: MealPlanEntry, calendar: Calendar) async {
        guard let next = dayAfter(entry, calendar) else { return }
        let leftovers = MealPlanEntry(recipeID: entry.recipeID, title: entry.title, day: DayKey.string(from: next, calendar: calendar), meal: entry.meal)
        await update(leftovers)
        ToastCenter.shared.show("Leftovers planned for \(next.formatted(.dateTime.weekday(.wide)))", symbol: "calendar.badge.plus") { [weak self] in
            await self?.remove(leftovers)
        }
    }

    func removeWithUndo(_ entry: MealPlanEntry) async {
        await remove(entry)
        ToastCenter.shared.show("Removed \(entry.title)", symbol: "trash") { [weak self] in await self?.update(entry) }
    }
}
