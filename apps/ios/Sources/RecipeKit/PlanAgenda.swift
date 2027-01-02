import Foundation

/// A stretch of the plan as a list: each planned day on its own, leftovers joined to the day they were cooked, and free days in a row as one.
public struct PlanAgenda: Equatable, Sendable {
    public struct Row: Equatable, Identifiable, Sendable {
        /// More than one for leftovers, or for free days folded together.
        public let days: [String]
        /// What the days are known by, one a day. Empty when they're free.
        public let dishes: [MealPlanEntry]
        /// The day's other meals, in the order they're eaten.
        public let others: [MealPlanEntry]

        public var id: String { days[0] }
        public var isFree: Bool { dishes.isEmpty }
        public var isFolded: Bool { isFree && days.count > 1 }

        public func lacks(_ meal: Meal) -> Bool { !(dishes + others).contains { $0.meal == meal } }
    }

    public let rows: [Row]

    /// - Parameters:
    ///   - meal: the one a day is known by when it has several.
    ///   - apart: free days that keep a row of their own.
    public init(
        _ entries: [MealPlanEntry], from first: Date, through last: Date, leading meal: Meal = .dinner, apart: Set<String> = [],
        calendar: Calendar = .current, minutes: (MealPlanEntry) -> Int? = { _ in nil }
    ) {
        let byDay = Dictionary(grouping: entries, by: \.day), runs = PlanRuns(entries, calendar: calendar)
        let meals = [meal] + [Meal.dinner, .lunch, .breakfast, .snack].filter { $0 != meal }
        var rows: [Row] = []
        var day = calendar.startOfDay(for: first)
        while day <= last {
            let key = DayKey.string(from: day, calendar: calendar)
            let planned = (byDay[key] ?? []).sorted(by: MealPlanEntry.dayOrder)
            if let dish = meals.lazy.compactMap({ meal in planned.first { $0.meal == meal } }).first {
                let others = planned.filter { $0.id != dish.id }
                if others.isEmpty, let row = rows.last, row.others.isEmpty, let before = row.dishes.last,
                   runs[dish]?.previous == before.id, runs.cookedEarlier(dish, minutes: minutes(dish), calendar: calendar) != nil {
                    rows[rows.count - 1] = Row(days: row.days + [key], dishes: row.dishes + [dish], others: [])
                } else {
                    rows.append(Row(days: [key], dishes: [dish], others: others))
                }
            } else if !apart.contains(key), let row = rows.last, row.isFree, !apart.contains(row.days[row.days.count - 1]) {
                rows[rows.count - 1] = Row(days: row.days + [key], dishes: [], others: [])
            } else {
                rows.append(Row(days: [key], dishes: [], others: []))
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        self.rows = rows
    }

    /// The first day from `first` on with nothing for `meal`.
    public static func nextOpen(for meal: Meal, in entries: [MealPlanEntry], from first: Date, calendar: Calendar = .current) -> Date {
        let taken = Set(entries.filter { $0.meal == meal }.map(\.day))
        var day = calendar.startOfDay(for: first)
        while taken.contains(DayKey.string(from: day, calendar: calendar)), let next = calendar.date(byAdding: .day, value: 1, to: day) { day = next }
        return day
    }
}
