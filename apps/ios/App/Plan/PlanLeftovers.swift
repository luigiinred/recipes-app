import RecipeKit
import SwiftUI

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
