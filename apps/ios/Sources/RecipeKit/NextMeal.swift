import Foundation

/// What to cook next and when to start, for one moment in time.
public struct NextMeal: Equatable, Sendable {
    public struct Dish: Codable, Hashable, Identifiable, Sendable {
        public var id: UUID
        public var title: String
        public var minutes: Int?
        public var hasSteps: Bool
        public var lastMadeDay: String?

        public init(id: UUID, title: String, minutes: Int? = nil, hasSteps: Bool = true, lastMadeDay: String? = nil) {
            self.id = id
            self.title = title
            self.minutes = minutes
            self.hasSteps = hasSteps
            self.lastMadeDay = lastMadeDay
        }

        public init(_ recipe: Recipe, calendar: Calendar = .current) {
            self.init(id: recipe.id, title: recipe.title, minutes: recipe.totalMinutes.flatMap { $0 > 0 ? $0 : nil }, hasSteps: !recipe.steps.isEmpty,
                      lastMadeDay: recipe.lastMade.map { DayKey.string(from: $0, calendar: calendar) })
        }
    }

    public struct Cooking: Codable, Equatable, Sendable {
        public var recipeID: UUID
        public var step: Int
        public var lastActive: Date
        public var timerEndsAt: Date?

        public init(recipeID: UUID, step: Int = 0, lastActive: Date, timerEndsAt: Date? = nil) {
            self.recipeID = recipeID
            self.step = step
            self.lastActive = lastActive
            self.timerEndsAt = timerEndsAt
        }

        /// Without an end, a forgotten session would still say Cooking after the meal.
        public static let idleLimit: TimeInterval = 4 * 3600

        public var expires: Date { max(lastActive.addingTimeInterval(Self.idleLimit), timerEndsAt ?? .distantPast) }
    }

    /// One meal of a day, with the dish that stands for it.
    public struct Sitting: Equatable, Identifiable, Sendable {
        public var entry: MealPlanEntry
        /// Nil for a typed meal, or a recipe that isn't on this device.
        public var dish: Dish?
        public var others: [MealPlanEntry]
        public var eatAt: Date
        /// Nil when there's nothing to cook or no time to go by.
        public var start: Date?
        /// Set once it's too late to start on time.
        public var readyAround: Date?
        /// The day these leftovers were cooked.
        public var cookedOn: Date?
        public var daysAway: Int

        public var id: UUID { entry.id }
        public var meal: Meal { entry.meal }
        public var canCook: Bool { dish?.hasSteps == true && cookedOn == nil }

        public func isTimeToStart(at now: Date) -> Bool { start.map { $0 <= now } == true && readyAround == nil }
    }

    public struct Idea: Equatable, Sendable {
        public var choices: [Choice]
        public var meal: Meal
        public var day: String
        public var eatAt: Date
        public var daysAway: Int

        public struct Choice: Equatable, Identifiable, Sendable {
            public var dish: Dish
            /// Nil when it can't be ready in time, or has no time to go by.
            public var start: Date?
            public var id: UUID { dish.id }
        }
    }

    public enum Moment: Equatable, Sendable {
        case cooking(Dish, step: Int)
        /// The meals still to come, soonest first: several today, or tomorrow's first.
        case planned([Sitting])
        case after(Sitting)
        /// Nothing planned. `choices` is empty when no recipe has steps.
        case idea(Idea)
    }

    public var moment: Moment
    /// When the answer itself changes.
    public var nextChange: Date
    /// When only a "ready around" time moves on.
    public var nextClockChange: Date?
}

extension NextMeal {
    /// Up Next, then favorites, then whatever was made longest ago.
    public static func ideas(upNext: [UUID], favorites: Set<UUID>, dishes: [Dish]) -> [Dish] {
        let rank = Dictionary(upNext.enumerated().map { ($1, $0) }, uniquingKeysWith: min)
        func key(_ dish: Dish) -> (Int, Int, String, String, String) {
            let place = rank[dish.id]
            return (place == nil ? (favorites.contains(dish.id) ? 1 : 2) : 0, place ?? 0, dish.lastMadeDay ?? "", dish.title, dish.id.uuidString)
        }
        return dishes.filter(\.hasSteps).map { (key($0), $0) }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// Dinner, unless the next seven days have none and another meal has some.
    public static func weekMeal(plan: [MealPlanEntry], hiddenMeals: Set<Meal> = [], now: Date, calendar: Calendar = .current) -> Meal {
        let days = Set(week(from: now, calendar).map { DayKey.string(from: $0, calendar: calendar) })
        let shown = [Meal.dinner, .lunch, .breakfast].filter { !hiddenMeals.contains($0) }
        let planned = Set(plan.filter { days.contains($0.day) }.map(\.meal))
        return shown.first { planned.contains($0) } ?? shown.first ?? .dinner
    }

    static func week(from now: Date, _ calendar: Calendar) -> [Date] {
        let today = calendar.startOfDay(for: now)
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: today) }
    }

    /// Starting time to eat at `eatAt`, on a five-minute mark.
    static func start(_ minutes: Int, before eatAt: Date) -> Date { rounded(eatAt.addingTimeInterval(Double(-minutes * 60)), .down) }

    static func rounded(_ date: Date, _ rule: FloatingPointRoundingRule) -> Date {
        Date(timeIntervalSinceReferenceDate: (date.timeIntervalSinceReferenceDate / 300).rounded(rule) * 300)
    }

    static func time(_ meal: Meal, on day: Date, _ mealtimes: Mealtimes, _ calendar: Calendar) -> Date {
        let minutes = mealtimes[meal]
        return calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: day) ?? day
    }

    /// What's next from `now`, or what `day` holds when it's another day.
    public static func resolve(
        plan: [MealPlanEntry],
        dishes: [UUID: Dish],
        ideas: [Dish] = [],
        cooking: Cooking? = nil,
        mealtimes: Mealtimes = Mealtimes(),
        hiddenMeals: Set<Meal> = [],
        on day: Date? = nil,
        now: Date,
        calendar: Calendar = .current
    ) -> NextMeal {
        let resolver = Resolver(plan: plan.filter { !hiddenMeals.contains($0.meal) }, dishes: dishes, ideas: ideas, cooking: cooking,
                 mealtimes: mealtimes, hiddenMeals: hiddenMeals, now: now, calendar: calendar)
        guard let day, !calendar.isDate(day, inSameDayAs: now) else { return resolver.answer() }
        return resolver.answer(on: calendar.startOfDay(for: day))
    }
}

private struct Resolver {
    let plan: [MealPlanEntry]
    let dishes: [UUID: NextMeal.Dish]
    let ideas: [NextMeal.Dish]
    let cooking: NextMeal.Cooking?
    let mealtimes: Mealtimes
    let hiddenMeals: Set<Meal>
    let now: Date
    let calendar: Calendar

    /// A start this late is still on time.
    private static let grace: TimeInterval = 5 * 60
    private static let askAfter: TimeInterval = 3600

    private var today: Date { calendar.startOfDay(for: now) }
    private var tomorrow: Date { calendar.date(byAdding: .day, value: 1, to: today) ?? today.addingTimeInterval(86_400) }

    func answer() -> NextMeal {
        if let cooking, cooking.expires > now, let dish = dishes[cooking.recipeID] {
            return NextMeal(moment: .cooking(dish, step: cooking.step), nextChange: cooking.expires)
        }
        let sittings = sittings(on: today)
        let coming = sittings.filter { !isDone($0) && $0.eatAt.addingTimeInterval(Self.askAfter) > now }
        if !coming.isEmpty { return planned(coming) }
        if let last = sittings.last, last.canCook, !isDone(last) { return NextMeal(moment: .after(last), nextChange: tomorrow) }

        let next = self.sittings(on: tomorrow).first
        let meal = NextMeal.weekMeal(plan: plan, hiddenMeals: hiddenMeals, now: now, calendar: calendar)
        let tonight = NextMeal.time(meal, on: today, mealtimes, calendar)
        if now < tonight, !sittings.contains(where: { $0.meal == meal }) {
            let idea = idea(meal, on: today)
            if next == nil || idea.choices.contains(where: { $0.start != nil }) { return suggestion(idea) }
        }
        if let next { return NextMeal(moment: .planned([next]), nextChange: tomorrow) }
        return suggestion(idea(meal, on: tomorrow))
    }

    func answer(on day: Date) -> NextMeal {
        let sittings = sittings(on: day)
        if !sittings.isEmpty { return NextMeal(moment: .planned(sittings), nextChange: tomorrow) }
        return suggestion(idea(NextMeal.weekMeal(plan: plan, hiddenMeals: hiddenMeals, now: now, calendar: calendar), on: day))
    }

    private func planned(_ sittings: [NextMeal.Sitting]) -> NextMeal {
        var changes = [tomorrow]
        for sitting in sittings {
            changes.append(sitting.eatAt.addingTimeInterval(Self.askAfter))
            guard let start = sitting.start else { continue }
            changes += [start, start.addingTimeInterval(Self.grace + 1)]
        }
        let clocks = sittings.compactMap { sitting -> Date? in
            guard let ready = sitting.readyAround, let minutes = sitting.dish?.minutes else { return nil }
            return ready.addingTimeInterval(Double(-minutes * 60) + 1)
        }
        return NextMeal(moment: .planned(sittings), nextChange: first(of: changes), nextClockChange: clocks.filter { $0 > now }.min())
    }

    private func suggestion(_ idea: NextMeal.Idea) -> NextMeal {
        var changes = [tomorrow]
        if idea.daysAway == 0 {
            changes.append(idea.eatAt)
            changes += idea.choices.compactMap { $0.start?.addingTimeInterval(Self.grace + 1) }
        }
        return NextMeal(moment: .idea(idea), nextChange: first(of: changes))
    }

    private func first(of dates: [Date]) -> Date { dates.filter { $0 > now }.min() ?? tomorrow }

    private func idea(_ meal: Meal, on day: Date) -> NextMeal.Idea {
        let eatAt = NextMeal.time(meal, on: day, mealtimes, calendar)
        let cookable = ideas.filter(\.hasSteps)
        let inTime = cookable.filter { dish in
            guard let minutes = dish.minutes else { return true }
            return now <= NextMeal.start(minutes, before: eatAt).addingTimeInterval(Self.grace)
        }
        let choices = inTime.isEmpty
            ? cookable.map { NextMeal.Idea.Choice(dish: $0) }
            : inTime.map { dish in NextMeal.Idea.Choice(dish: dish, start: dish.minutes.map { NextMeal.start($0, before: eatAt) }) }
        return NextMeal.Idea(choices: choices, meal: meal, day: DayKey.string(from: day, calendar: calendar), eatAt: eatAt, daysAway: daysAway(day))
    }

    private func daysAway(_ day: Date) -> Int { calendar.dateComponents([.day], from: today, to: day).day ?? 0 }

    private func sittings(on day: Date) -> [NextMeal.Sitting] {
        let key = DayKey.string(from: day, calendar: calendar)
        let entries = plan.filter { $0.day == key }.sorted(by: MealPlanEntry.dayOrder)
        return Dictionary(grouping: entries, by: \.meal)
            .map { meal, entries in sitting(entries, at: NextMeal.time(meal, on: day, mealtimes, calendar), daysAway: daysAway(day)) }
            .sorted { ($0.eatAt, $0.meal.order) < ($1.eatAt, $1.meal.order) }
    }

    private func sitting(_ entries: [MealPlanEntry], at eatAt: Date, daysAway: Int) -> NextMeal.Sitting {
        func cooks(_ entry: MealPlanEntry) -> Bool { recipe(entry)?.hasSteps == true && cookedOn(entry) == nil }
        let entry = entries.first { cooks($0) && !isMade($0) } ?? entries.first(where: cooks) ?? entries[0]
        let dish = recipe(entry)
        var sitting = NextMeal.Sitting(entry: entry, dish: dish, others: entries.filter { $0.id != entry.id }, eatAt: eatAt,
                                       cookedOn: cookedOn(entry), daysAway: daysAway)
        guard sitting.canCook, let minutes = dish?.minutes else { return sitting }
        let start = NextMeal.start(minutes, before: eatAt)
        sitting.start = start
        if now > start.addingTimeInterval(Self.grace) { sitting.readyAround = NextMeal.rounded(now.addingTimeInterval(Double(minutes * 60)), .up) }
        return sitting
    }

    private func recipe(_ entry: MealPlanEntry) -> NextMeal.Dish? { entry.recipeID.flatMap { dishes[$0] } }

    private func isDone(_ sitting: NextMeal.Sitting) -> Bool { sitting.canCook && isMade(sitting.entry) }

    private func isMade(_ entry: MealPlanEntry) -> Bool { recipe(entry)?.lastMadeDay == entry.day }

    private func cookedOn(_ entry: MealPlanEntry) -> Date? {
        LeftoverRule.cookedOn(entry, in: plan, minutes: recipe(entry)?.minutes, calendar: calendar)
    }
}

/// The same recipe at the same meal on the day before means it's already cooked, unless it's quick enough to make again.
enum LeftoverRule {
    static let quickMinutes = 20

    static func cookedOn(_ entry: MealPlanEntry, in plan: [MealPlanEntry], minutes: Int?, calendar: Calendar) -> Date? {
        guard let recipe = entry.recipeID, (minutes ?? quickMinutes) >= quickMinutes, let day = DayKey.date(from: entry.day, calendar: calendar) else { return nil }
        let days = Set(plan.filter { $0.recipeID == recipe && $0.meal == entry.meal }.map(\.day))
        var first = day
        while let earlier = calendar.date(byAdding: .day, value: -1, to: first), days.contains(DayKey.string(from: earlier, calendar: calendar)) { first = earlier }
        return first == day ? nil : first
    }
}
