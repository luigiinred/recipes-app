import Foundation

/// The same recipe at the same meal on following days: cooked once, then eaten again. Worked out from the plan, never stored.
public struct PlanRuns: Sendable {
    public struct Link: Hashable, Sendable {
        /// The day it was cooked, as a `DayKey`.
        public let cookedOn: String
        public let previous: UUID?
        public let next: UUID?
    }

    /// Anything quicker than this is made again rather than left over.
    public static let quickMinutes = 20

    private let links: [UUID: Link]

    public init(_ entries: [MealPlanEntry], calendar: Calendar = .current) {
        struct Dish: Hashable { let recipe: UUID, meal: Meal }
        var dishes: [Dish: [String: MealPlanEntry]] = [:]
        for entry in entries.sorted(by: MealPlanEntry.dayOrder) {
            guard let recipe = entry.recipeID else { continue }
            let dish = Dish(recipe: recipe, meal: entry.meal)
            // Planned twice at one meal, only the first joins its neighbors.
            if dishes[dish]?[entry.day] == nil { dishes[dish, default: [:]][entry.day] = entry }
        }
        var links: [UUID: Link] = [:]
        for byDay in dishes.values where byDay.count > 1 {
            var previous: MealPlanEntry?
            var cookedOn = ""
            for day in byDay.keys.sorted() {
                guard let entry = byDay[day] else { continue }
                if let last = previous, Self.day(after: last.day, calendar) == day {
                    links[last.id] = Link(cookedOn: cookedOn, previous: links[last.id]?.previous, next: entry.id)
                    links[entry.id] = Link(cookedOn: cookedOn, previous: last.id, next: nil)
                } else {
                    cookedOn = day
                }
                previous = entry
            }
        }
        self.links = links
    }

    public subscript(_ entry: MealPlanEntry) -> Link? { links[entry.id] }

    /// Nothing to cook: it was made on an earlier day of its run.
    public func isLeftover(_ entry: MealPlanEntry) -> Bool { links[entry.id]?.previous != nil }

    /// "Leftovers from Sunday", or "Again" for something quick enough to make fresh. Nil for a meal that's cooked that day.
    public func note(for entry: MealPlanEntry, minutes: Int?, calendar: Calendar = .current) -> String? {
        guard let link = links[entry.id], link.previous != nil else { return nil }
        if let minutes, minutes < Self.quickMinutes { return "Again" }
        guard let day = DayKey.date(from: link.cookedOn, calendar: calendar) else { return "Leftovers" }
        return "Leftovers from \(day.formatted(.dateTime.weekday(.wide)))"
    }

    private static func day(after key: String, _ calendar: Calendar) -> String? {
        DayKey.date(from: key, calendar: calendar).flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }.map { DayKey.string(from: $0, calendar: calendar) }
    }
}
