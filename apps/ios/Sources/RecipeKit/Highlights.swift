import Foundation

/// The pages at the top of Kitchen: up to five reasons to cook something, the one that fits the moment first.
public struct Highlights: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Identifiable, Sendable {
        case now, leftOff, upNext, site, makeAgain
        public var id: Self { self }
    }

    public enum Reason: Equatable, Sendable {
        case now(NextMeal)
        case leftOff(opened: Date)
        case upNext(since: Date)
        case makeAgain(lastMade: Date)
    }

    public struct Page: Equatable, Identifiable, Sendable {
        public var reason: Reason
        /// Nil only on the first kind, when the meal has no recipe or nothing is planned.
        public var dish: NextMeal.Dish?
        /// The day it was given since the pages were chosen.
        public var plannedFor: Date?

        public var id: Kind { kind }
        public var kind: Kind {
            switch reason {
            case .now: .now
            case .leftOff: .leftOff
            case .upNext: .upNext
            case .makeAgain: .makeAgain
            }
        }
    }

    public struct Input: Sendable {
        public var recipes: [Recipe]
        public var dishes: [UUID: NextMeal.Dish]
        public var plan: [MealPlanEntry]
        public var upNext: [UpNextItem]
        public var cooking: NextMeal.Cooking?
        public var opened: [UUID: Date]
        public var off: Set<Kind>
        public var ratingStyle: RatingStyle
        public var mealtimes: Mealtimes
        public var hiddenMeals: Set<Meal>
        public var now: Date
        public var calendar: Calendar

        public init(recipes: [Recipe], dishes: [UUID: NextMeal.Dish]? = nil, plan: [MealPlanEntry] = [], upNext: [UpNextItem] = [], cooking: NextMeal.Cooking? = nil,
                    opened: [UUID: Date] = [:], off: Set<Kind> = [], ratingStyle: RatingStyle = .favorites, mealtimes: Mealtimes = Mealtimes(),
                    hiddenMeals: Set<Meal> = [], now: Date, calendar: Calendar = .current) {
            self.recipes = recipes
            self.dishes = dishes ?? Dictionary(recipes.map { ($0.id, NextMeal.Dish($0, calendar: calendar)) }) { $1 }
            self.plan = plan
            self.upNext = upNext
            self.cooking = cooking
            self.opened = opened
            self.off = off
            self.ratingStyle = ratingStyle
            self.mealtimes = mealtimes
            self.hiddenMeals = hiddenMeals
            self.now = now
            self.calendar = calendar
        }
    }

    /// How long someone can be away and still come back to the same pages.
    public static let keptFor: TimeInterval = 5 * 60

    public private(set) var pages: [Page]
    private var knownEntries: Set<UUID>

    public subscript(kind: Kind) -> Page? { pages.first { $0.kind == kind } }
}

// MARK: Switches

extension Highlights {
    /// The kinds that are off. `saved` is nil until someone touches a switch; until then, sections they hid decide.
    public static func off(saved: String?, hiddenSections: Set<String>) -> Set<Kind> {
        if hiddenSections.contains("today") { return Set(Kind.allCases) }
        if let saved { return Set(saved.split(separator: ",").compactMap { Kind(rawValue: String($0)) }) }
        let sections: [String: Kind] = ["recent": .leftOff, "upNext": .upNext, "feeds": .site, "favorites": .makeAgain]
        return Set(hiddenSections.compactMap { sections[$0] })
    }

    public static func saved(_ off: Set<Kind>) -> String { Kind.allCases.filter(off.contains).map(\.rawValue).joined(separator: ",") }
}

// MARK: Choosing

extension Highlights {
    /// Chooses the pages and their order.
    public static func resolve(_ input: Input) -> Highlights {
        let picker = Picker(input)
        let leftOff = input.off.contains(.leftOff) ? [] : picker.leftOff()
        let justOpened = leftOff.first.flatMap { picker.isJustOpened($0.date) ? $0.id : nil }
        var pages: [Page] = [], used: Set<UUID> = []

        func add(_ candidates: [Picker.Candidate], _ reason: (Date) -> Reason) {
            guard let pick = candidates.first(where: { !used.contains($0.id) }), let dish = input.dishes[pick.id] else { return }
            used.insert(pick.id)
            pages.append(Page(reason: reason(pick.date), dish: dish))
        }

        var next: NextMeal?
        if !input.off.contains(.now) {
            let answer = picker.now(last: justOpened)
            next = answer
            used = answer.shownRecipes
        }
        add(leftOff) { .leftOff(opened: $0) }
        if !input.off.contains(.upNext) { add(picker.upNext()) { .upNext(since: $0) } }
        if !input.off.contains(.makeAgain) { add(picker.makeAgain()) { .makeAgain(lastMade: $0) } }

        if let next {
            pages.insert(Page(now: next, avoiding: Set(pages.compactMap(\.dish?.id))), at: 0)
            let today = DayKey.string(from: input.now, calendar: input.calendar)
            let isJustOpened = if case .leftOff(let opened)? = pages.first(where: { $0.kind == .leftOff })?.reason { picker.isJustOpened(opened) } else { false }
            let lead = lead(among: pages.map(\.kind), now: next.moment, justOpened: isJustOpened,
                            hasPlanToday: input.plan.contains { $0.day == today && !input.hiddenMeals.contains($0.meal) })
            if let index = pages.firstIndex(where: { $0.kind == lead }) { pages.insert(pages.remove(at: index), at: 0) }
        }
        return Highlights(pages: pages, knownEntries: Set(input.plan.map(\.id)))
    }

    static func lead(among kinds: [Kind], now moment: NextMeal.Moment, justOpened: Bool, hasPlanToday: Bool) -> Kind {
        let isIdeaToday: Bool
        switch moment {
        case .cooking, .after: return .now
        case .planned(let sittings):
            if sittings.contains(where: { $0.daysAway == 0 }) { return .now }
            isIdeaToday = false
        case .idea(let idea): isIdeaToday = idea.daysAway == 0
        }
        if justOpened, isIdeaToday || !hasPlanToday, kinds.contains(.leftOff) { return .leftOff }
        if isIdeaToday { return .now }
        return [.site, .leftOff, .makeAgain, .upNext].first(where: kinds.contains) ?? .now
    }

    /// The same pages in the same order with today's facts, minus any whose recipe is gone.
    public func updated(_ input: Input) -> Highlights {
        var result = self
        let dates = Dictionary(input.recipes.lazy.filter { recipe in pages.contains { $0.dish?.id == recipe.id } }.map { ($0.id, $0.lastMade) }) { $1 }
        let cooking = input.cooking.flatMap { $0.expires > input.now ? $0.recipeID : nil }
        let hasNow = self[.now] != nil
        result.pages = pages.compactMap { page in
            guard page.kind != .now else { return page }
            guard let id = page.dish?.id, let dish = input.dishes[id], !hasNow || id != cooking else { return nil }
            var page = page
            page.dish = dish
            page.plannedFor = input.plan.filter { $0.recipeID == id && !knownEntries.contains($0.id) }.map(\.day).min()
                .flatMap { DayKey.date(from: $0, calendar: input.calendar) }
            switch page.reason {
            case .leftOff(let opened): page.reason = .leftOff(opened: max(opened, min(input.opened[id] ?? opened, input.now)))
            case .makeAgain(let last): page.reason = .makeAgain(lastMade: (dates[id] ?? nil) ?? last)
            case .upNext, .now: break
            }
            return page
        }
        if let index = result.pages.firstIndex(where: { $0.kind == .now }) {
            let others = Set(result.pages.compactMap { $0.kind == .now ? nil : $0.dish?.id })
            result.pages[index] = Page(now: Picker(input).now(first: pages[index].dish?.id), avoiding: others)
        }
        return result
    }
}

private extension Highlights.Page {
    init(now next: NextMeal, avoiding others: Set<UUID>) {
        var next = next
        if case .idea(var idea) = next.moment {
            idea.choices.removeAll { others.contains($0.id) }
            next.moment = .idea(idea)
        }
        self.init(reason: .now(next), dish: next.shownDish)
    }
}

private extension NextMeal {
    var shownDish: Dish? {
        switch moment {
        case .cooking(let dish, _): dish
        case .planned(let sittings): sittings.first?.dish
        case .after(let sitting): sitting.dish
        case .idea(let idea): idea.choices.first?.dish
        }
    }

    var shownRecipes: Set<UUID> {
        guard case .planned(let sittings) = moment else { return Set([shownDish?.id].compactMap(\.self)) }
        return Set(sittings.flatMap { [$0.entry.recipeID] + $0.others.map(\.recipeID) }.compactMap(\.self))
    }
}

private struct Picker {
    struct Candidate {
        var id: UUID
        var date: Date
    }

    private static let turns = 5
    private static let justOpened: TimeInterval = 3 * 3600

    private let input: Highlights.Input
    private let recipes: [UUID: Recipe]
    private let planned: Set<UUID>
    private let queue: [Candidate]
    private let liked: [Recipe]

    init(_ input: Highlights.Input) {
        self.input = input
        recipes = Dictionary(input.recipes.map { ($0.id, $0) }) { $1 }
        let week = Set(NextMeal.week(from: input.now, input.calendar).map { DayKey.string(from: $0, calendar: input.calendar) })
        planned = Set(input.plan.filter { week.contains($0.day) }.compactMap(\.recipeID))
        queue = input.upNext.compactMap { item in if case .recipe(let recipe) = item { Candidate(id: recipe.id, date: item.queuedAt) } else { nil } }
        liked = input.recipes.filter { input.ratingStyle == .stars ? ($0.rating ?? 0) >= 4 : $0.isFavorite }
    }

    func isJustOpened(_ date: Date) -> Bool { input.now.timeIntervalSince(date) <= Self.justOpened }

    func now(first: UUID? = nil, last: UUID? = nil) -> NextMeal {
        let ranked = NextMeal.ideas(upNext: queue.map(\.id), favorites: Set(liked.map(\.id)), dishes: Array(input.dishes.values))
        let free = ranked.filter { !planned.contains($0.id) }
        var ideas = takingTurns(free.isEmpty ? ranked : free)
        if let first, let index = ideas.firstIndex(where: { $0.id == first }) { ideas.insert(ideas.remove(at: index), at: 0) }
        if let last, let index = ideas.firstIndex(where: { $0.id == last }) { ideas.append(ideas.remove(at: index)) }
        return NextMeal.resolve(plan: input.plan, dishes: input.dishes, ideas: ideas, cooking: input.cooking, mealtimes: input.mealtimes,
                                hiddenMeals: input.hiddenMeals, now: input.now, calendar: input.calendar)
    }

    func leftOff() -> [Candidate] {
        guard let oldest = input.calendar.date(byAdding: .day, value: -3, to: input.now) else { return [] }
        let queued = Set(queue.map(\.id))
        return input.opened.compactMap { id, date -> Candidate? in
            // A screen's clock can be a little behind an opening. One far ahead means the device's date was changed.
            guard date >= oldest, date.timeIntervalSince(input.now) < 86_400, let recipe = recipes[id], !planned.contains(id), !queued.contains(id),
                  recipe.lastMade.map({ $0 < date }) ?? true else { return nil }
            return Candidate(id: id, date: min(date, input.now))
        }
        .sorted(by: newestFirst)
    }

    func upNext() -> [Candidate] { takingTurns(queue.filter { recipes[$0.id] != nil && !planned.contains($0.id) }.sorted(by: oldestFirst)) }

    func makeAgain() -> [Candidate] {
        guard let cutoff = input.calendar.date(byAdding: .day, value: -30, to: input.calendar.startOfDay(for: input.now)) else { return [] }
        return takingTurns(liked.compactMap { recipe in
            guard !planned.contains(recipe.id), let last = recipe.lastMade, last < cutoff else { return nil }
            return Candidate(id: recipe.id, date: last)
        }.sorted(by: oldestFirst))
    }

    /// Starts the best few at the day's turn. The rest follow, for when those are taken.
    private func takingTurns<T>(_ items: [T]) -> [T] {
        let best = items.prefix(Self.turns)
        guard best.count > 1 else { return items }
        let turn = dayNumber % best.count
        return Array(best[turn...] + best[..<turn] + items.dropFirst(best.count))
    }

    // Counted in GMT from the local date: `ordinality(of: .day, in: .era)` changes at midnight GMT.
    private var dayNumber: Int {
        var flat = input.calendar
        flat.timeZone = .gmt
        let date = flat.date(from: input.calendar.dateComponents([.era, .year, .month, .day], from: input.now)) ?? input.now
        return max(0, Int(date.timeIntervalSince1970 / 86_400))
    }

    private func oldestFirst(_ a: Candidate, _ b: Candidate) -> Bool { (a.date, a.id.uuidString) < (b.date, b.id.uuidString) }
    private func newestFirst(_ a: Candidate, _ b: Candidate) -> Bool { (b.date, a.id.uuidString) < (a.date, b.id.uuidString) }
}
