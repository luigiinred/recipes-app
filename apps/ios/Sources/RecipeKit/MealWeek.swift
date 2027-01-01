import Foundation

/// Seven days of one meal from today, for the strip under the next dish.
public struct MealWeek: Equatable, Sendable {
    public struct Day: Equatable, Identifiable, Sendable {
        public var key: String
        public var date: Date
        /// The chosen meal's entries, the dish to cook first.
        public var entries: [MealPlanEntry]
        public var dish: NextMeal.Dish?
        public var isLeftover: Bool
        /// The next day eats this day's cooking.
        public var carriesOver: Bool
        public var start: Date?
        /// Other meals with something planned.
        public var otherMeals: [Meal]

        public var id: String { key }
        public var entry: MealPlanEntry? { entries.first }
    }

    public var meal: Meal
    public var days: [Day]
    /// Nothing planned in the last four weeks or ahead.
    public var isUnused: Bool

    public var title: String {
        switch meal {
        case .breakfast: "Breakfasts"
        case .lunch: "Lunches"
        case .dinner: "Dinners"
        case .snack: "Snacks"
        }
    }

    public static func resolve(plan: [MealPlanEntry], dishes: [UUID: NextMeal.Dish], mealtimes: Mealtimes = Mealtimes(), hiddenMeals: Set<Meal> = [],
                               now: Date, calendar: Calendar = .current) -> MealWeek {
        let plan = plan.filter { !hiddenMeals.contains($0.meal) }
        let meal = NextMeal.weekMeal(plan: plan, hiddenMeals: hiddenMeals, now: now, calendar: calendar)
        let byDay = Dictionary(grouping: plan, by: \.day)
        func dish(_ entry: MealPlanEntry) -> NextMeal.Dish? { entry.recipeID.flatMap { dishes[$0] } }
        func isLeftover(_ entry: MealPlanEntry) -> Bool { LeftoverRule.cookedOn(entry, in: plan, minutes: dish(entry)?.minutes, calendar: calendar) != nil }
        var days = NextMeal.week(from: now, calendar).map { date in
            let key = DayKey.string(from: date, calendar: calendar)
            let all = (byDay[key] ?? []).sorted(by: MealPlanEntry.dayOrder)
            var entries = all.filter { $0.meal == meal }
            if let first = entries.firstIndex(where: { dish($0)?.hasSteps == true && !isLeftover($0) }) {
                entries.insert(entries.remove(at: first), at: 0)
            }
            let main = entries.first.flatMap(dish)
            let leftover = entries.first.map(isLeftover) ?? false
            let eatAt = NextMeal.time(meal, on: date, mealtimes, calendar)
            return Day(key: key, date: date, entries: entries, dish: main, isLeftover: leftover, carriesOver: false,
                       start: main?.hasSteps == true && !leftover ? main?.minutes.map { NextMeal.start($0, before: eatAt) } : nil,
                       otherMeals: Meal.allCases.filter { other in other != meal && all.contains { $0.meal == other } })
        }
        for index in days.indices.dropLast() where days[index + 1].isLeftover {
            days[index].carriesOver = days[index].entry?.recipeID == days[index + 1].entry?.recipeID
        }
        let oldest = DayKey.string(from: calendar.date(byAdding: .day, value: -28, to: now) ?? now, calendar: calendar)
        return MealWeek(meal: meal, days: days, isUnused: !plan.contains { $0.day >= oldest })
    }

    /// "Thursday, 30 min, with Lentil Salad. Lunch is planned too."
    public func line(for day: Day, now: Date, calendar: Calendar = .current, locale: Locale = .current) -> String {
        let isToday = calendar.isDate(day.date, inSameDayAs: now)
        var parts = [isToday ? "Today" : NextMeal.weekday(day.date, calendar: calendar, locale: locale)]
        if isToday, let start = day.start, start > now {
            parts.append("start around \(NextMeal.clock(start, calendar: calendar, locale: locale))")
        } else if day.isLeftover {
            parts.append("leftovers")
        } else if let minutes = day.dish?.minutes {
            parts.append(NextMeal.duration(minutes))
        }
        let others = day.entries.dropFirst().map(\.title)
        if !others.isEmpty { parts.append("with \(others.formatted(.list(type: .and).locale(locale)))") }
        var line = parts.joined(separator: ", ") + "."
        if !day.otherMeals.isEmpty {
            let names = day.otherMeals.enumerated().map { $0 == 0 ? $1.title : $1.rawValue }
            line += " \(names.formatted(.list(type: .and).locale(locale))) \(names.count == 1 ? "is" : "are") planned too."
        }
        return line
    }
}
