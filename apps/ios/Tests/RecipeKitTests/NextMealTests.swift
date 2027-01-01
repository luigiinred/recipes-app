import XCTest
@testable import RecipeKit

final class NextMealTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "America/Denver")!
        return calendar
    }()
    private let locale = Locale(identifier: "en_US")
    private let today = "2026-11-04", tomorrow = "2026-11-05"

    private let soup = NextMeal.Dish(id: UUID(), title: "Soup", minutes: 60)
    private let salad = NextMeal.Dish(id: UUID(), title: "Salad", minutes: 35)
    private let beef = NextMeal.Dish(id: UUID(), title: "Beef", minutes: 200)
    private let eggs = NextMeal.Dish(id: UUID(), title: "Eggs", minutes: 15)
    private let bread = NextMeal.Dish(id: UUID(), title: "Bread", minutes: nil)
    private let photo = NextMeal.Dish(id: UUID(), title: "Photo only", minutes: 30, hasSteps: false)

    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 4) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 11, day: day, hour: hour, minute: minute))!
    }

    private func entry(_ dish: NextMeal.Dish, _ day: String, _ meal: Meal = .dinner, position: Double? = nil) -> MealPlanEntry {
        MealPlanEntry(recipeID: dish.id, title: dish.title, day: day, meal: meal, position: position)
    }

    private func typed(_ title: String, _ day: String, _ meal: Meal = .dinner) -> MealPlanEntry { MealPlanEntry(title: title, day: day, meal: meal) }

    private func resolve(_ plan: [MealPlanEntry], made: [NextMeal.Dish] = [], madeOn: String? = nil, ideas: [NextMeal.Dish] = [], cooking: NextMeal.Cooking? = nil,
                         mealtimes: Mealtimes = Mealtimes(), hidden: Set<Meal> = [], now: Date) -> NextMeal {
        let all = [soup, salad, beef, eggs, bread, photo].map { dish in
            var dish = dish
            if made.contains(where: { $0.id == dish.id }) { dish.lastMadeDay = madeOn ?? today }
            return dish
        }
        return NextMeal.resolve(plan: plan, dishes: Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) }), ideas: ideas, cooking: cooking,
                                mealtimes: mealtimes, hiddenMeals: hidden, now: now, calendar: calendar)
    }

    private func sittings(_ next: NextMeal, file: StaticString = #filePath, line: UInt = #line) -> [NextMeal.Sitting] {
        guard case .planned(let sittings) = next.moment else { XCTFail("\(next.moment)", file: file, line: line); return [] }
        return sittings
    }

    private func line(_ next: NextMeal) -> String? { sittings(next).first?.line(calendar: calendar, locale: locale) }

    private func idea(_ next: NextMeal, line: UInt = #line) throws -> NextMeal.Idea {
        guard case .idea(let idea) = next.moment else { XCTFail("\(next.moment)", line: line); throw CancellationError() }
        return idea
    }

    // MARK: To cook

    func testSaysWhenToStart() {
        let next = resolve([entry(soup, today)], now: at(12))
        XCTAssertEqual(sittings(next).first?.start, at(17))
        XCTAssertEqual(line(next), "Start around 5:00 to eat at 6:00.")
        XCTAssertEqual(sittings(next).first?.when(calendar: calendar, locale: locale), "Tonight")
        XCTAssertEqual(next.nextChange, at(17))
        XCTAssertNil(next.nextClockChange)
        XCTAssertEqual(sittings(next).first?.isTimeToStart(at: at(12)), false)
        XCTAssertEqual(sittings(resolve([entry(soup, today)], now: at(17))).first?.isTimeToStart(at: at(17)), true)
    }

    func testStartRoundsDownToFiveMinutes() {
        var odd = salad
        odd.minutes = 22
        let next = NextMeal.resolve(plan: [entry(odd, today)], dishes: [odd.id: odd], now: at(12), calendar: calendar)
        XCTAssertEqual(sittings(next).first?.start, at(17, 35))
    }

    func testUpToFiveMinutesLateIsStillOnTime() {
        XCTAssertEqual(line(resolve([entry(soup, today)], now: at(17, 5))), "Start around 5:00 to eat at 6:00.")
        XCTAssertEqual(line(resolve([entry(soup, today)], now: at(17, 6))), "Takes 1 hr. Start now and it's ready around 6:10.")
    }

    func testLateSaysWhenItWouldBeReadyAndMovesOnlyTheClock() {
        let next = resolve([entry(beef, today)], now: at(17, 42))
        XCTAssertEqual(line(next), "Takes 3 hr 20 min. Start now and it's ready around 9:05.")
        XCTAssertEqual(next.nextClockChange, at(17, 45).addingTimeInterval(1))
        XCTAssertEqual(next.nextChange, at(19))
        XCTAssertEqual(line(resolve([entry(beef, today)], now: next.nextClockChange!)), "Takes 3 hr 20 min. Start now and it's ready around 9:10.")
    }

    func testNoTimeOnTheRecipe() {
        XCTAssertEqual(line(resolve([entry(bread, today)], now: at(12))), "Dinner is at 6:00.")
        XCTAssertEqual(sittings(resolve([entry(bread, today)], now: at(12))).first?.canCook, true)
    }

    func testChangedMealtimeMovesTheStart() {
        var times = Mealtimes()
        times[.dinner] = 19 * 60 + 30
        XCTAssertEqual(line(resolve([entry(soup, today)], mealtimes: times, now: at(12))), "Start around 6:30 to eat at 7:30.")
    }

    // MARK: Nothing to cook

    func testTypedLeftoversAndNoSteps() {
        XCTAssertEqual(line(resolve([typed("Pizza", today)], now: at(12))), "Dinner is at 6:00.")
        XCTAssertEqual(line(resolve([entry(photo, today)], now: at(12))), "Dinner is at 6:00.")
        let leftovers = resolve([entry(soup, "2026-11-02"), entry(soup, "2026-11-03"), entry(soup, today)], now: at(12))
        XCTAssertEqual(line(leftovers), "Leftovers from Monday. Dinner is at 6:00.")
        XCTAssertEqual(sittings(leftovers).first?.canCook, false)
    }

    func testQuickDishesAreMadeAgain() {
        XCTAssertEqual(line(resolve([entry(eggs, "2026-11-03"), entry(eggs, today)], now: at(12))), "Start around 5:45 to eat at 6:00.")
    }

    func testARecipeThatIsNotHereIsTyped() {
        let missing = MealPlanEntry(recipeID: UUID(), title: "From Mealie", day: today)
        XCTAssertEqual(line(resolve([missing], now: at(12))), "Dinner is at 6:00.")
        XCTAssertNil(sittings(resolve([missing], now: at(12))).first?.dish)
    }

    // MARK: Several

    func testSeveralMealsTodayComeInTheOrderTheyAreEaten() {
        let plan = [entry(soup, today), entry(eggs, today, .breakfast), typed("Apple", today, .snack), entry(salad, today, .lunch)]
        XCTAssertEqual(sittings(resolve(plan, now: at(7))).map(\.meal), [.breakfast, .lunch, .snack, .dinner])
        XCTAssertEqual(sittings(resolve(plan, now: at(9))).map(\.meal), [.lunch, .snack, .dinner], "breakfast gives way without asking")
    }

    func testTheFirstDishToCookStandsForTheMeal() {
        let plan = [typed("Bread", today), entry(salad, today, position: 1), entry(soup, today, position: 2)]
        let sitting = sittings(resolve(plan, now: at(12))).first
        XCTAssertEqual(sitting?.dish?.title, "Salad")
        XCTAssertEqual(sitting?.others.map(\.title), ["Soup", "Bread"])
        XCTAssertEqual(sittings(resolve(plan, made: [salad], now: at(12))).first?.dish?.title, "Soup", "with one made, the other is next")
    }

    func testHiddenMealsDoNotCount() {
        XCTAssertEqual(sittings(resolve([entry(eggs, today, .breakfast), entry(soup, today)], hidden: [.breakfast], now: at(7))).map(\.meal), [.dinner])
    }

    // MARK: After

    func testOnlyTheLastMealAsksUntilMidnight() {
        let plan = [entry(soup, today), entry(salad, tomorrow)]
        guard case .after(let sitting) = resolve(plan, now: at(19)).moment else { return XCTFail("should ask an hour after dinner") }
        XCTAssertEqual(sitting.dish?.id, soup.id)
        let late = resolve(plan, now: at(23, 59))
        guard case .after = late.moment else { return XCTFail("still asks before midnight") }
        XCTAssertEqual(late.nextChange, at(0, day: 5))
        XCTAssertEqual(sittings(resolve(plan, now: at(0, day: 5))).first?.dish?.id, salad.id)
    }

    func testMadeMovesOnToTomorrow() {
        let sitting = sittings(resolve([entry(soup, today), entry(salad, tomorrow)], made: [soup], now: at(19))).first
        XCTAssertEqual(sitting?.dish?.id, salad.id)
        XCTAssertEqual(sitting?.when(calendar: calendar, locale: locale), "Tomorrow")
        XCTAssertEqual(sitting?.start, at(17, 25, day: 5))
    }

    func testMadeOnAnotherDayIsNotDone() {
        XCTAssertEqual(sittings(resolve([entry(soup, today)], made: [soup], madeOn: "2026-11-01", now: at(12))).first?.dish?.id, soup.id)
    }

    func testTypedMealsAndLeftoversJustEnd() {
        XCTAssertEqual(sittings(resolve([typed("Pizza", today), entry(salad, tomorrow)], now: at(19))).first?.daysAway, 1)
        XCTAssertEqual(sittings(resolve([entry(soup, "2026-11-03"), entry(soup, today), entry(salad, tomorrow)], now: at(19))).first?.dish?.id, salad.id)
    }

    // MARK: Ideas

    func testBreakfastMadeWithNoDinnerAsksAboutTonight() throws {
        let plan = [entry(eggs, today, .breakfast), entry(soup, tomorrow)]
        let idea = try idea(resolve(plan, made: [eggs], ideas: [beef, salad], now: at(16)))
        XCTAssertEqual(idea.question(calendar: calendar, locale: locale), "Cook tonight?")
        XCTAssertEqual(idea.choices.map(\.dish.id), [salad.id], "beef can't be ready")
        XCTAssertEqual(idea.line(for: idea.choices[0], calendar: calendar, locale: locale), "Start around 5:25 to eat at 6:00.")
    }

    func testNothingInTimeGoesToTomorrowsMeal() {
        XCTAssertEqual(sittings(resolve([entry(soup, tomorrow)], ideas: [beef], now: at(16))).first?.dish?.id, soup.id)
    }

    func testNothingInTimeAndNothingPlannedKeepsTheLateOnesWithoutATime() throws {
        let idea = try idea(resolve([], ideas: [beef, photo], now: at(16)))
        XCTAssertEqual(idea.choices.map(\.dish.id), [beef.id])
        XCTAssertNil(idea.choices[0].start)
    }

    func testAfterDinnerAsksAboutTomorrow() throws {
        let idea = try idea(resolve([], ideas: [soup], now: at(20)))
        XCTAssertEqual(idea.question(calendar: calendar, locale: locale), "Cook tomorrow?")
        XCTAssertEqual(idea.day, tomorrow)
        XCTAssertEqual(idea.choices[0].start, at(17, day: 5))
    }

    func testAnIdeaLeavesWhenItCanNoLongerBeReady() throws {
        let next = resolve([], ideas: [soup, salad], now: at(12))
        XCTAssertEqual(next.nextChange, at(17, 5).addingTimeInterval(1))
        XCTAssertEqual(try idea(resolve([], ideas: [soup, salad], now: next.nextChange)).choices.map(\.dish.id), [salad.id])
    }

    func testIdeasGoUpNextThenFavoritesThenLongestSinceMade() {
        var recent = bread, old = salad
        recent.lastMadeDay = "2026-10-30"
        old.lastMadeDay = "2026-01-02"
        let order = NextMeal.ideas(upNext: [beef.id, soup.id], favorites: [eggs.id, soup.id], dishes: [recent, old, eggs, soup, beef, photo])
        XCTAssertEqual(order.map(\.title), ["Beef", "Soup", "Eggs", "Salad", "Bread"])
    }

    // MARK: Cooking

    func testCookingWinsUntilItIsForgotten() {
        let cooking = NextMeal.Cooking(recipeID: beef.id, step: 2, lastActive: at(15))
        let next = resolve([entry(soup, today)], cooking: cooking, now: at(16))
        XCTAssertEqual(next.moment, .cooking(beef, step: 2))
        XCTAssertEqual(next.nextChange, at(19))
        XCTAssertNotEqual(resolve([entry(soup, today)], cooking: cooking, now: at(19)).moment, .cooking(beef, step: 2))
        XCTAssertEqual(line(resolve([entry(salad, tomorrow)], cooking: cooking, now: at(7, day: 5))), "Start around 5:25 to eat at 6:00.")
    }

    func testARunningTimerKeepsItCooking() {
        let next = resolve([], cooking: NextMeal.Cooking(recipeID: beef.id, step: 2, lastActive: at(12), timerEndsAt: at(17)), now: at(16, 30))
        XCTAssertEqual(next.moment, .cooking(beef, step: 2))
        XCTAssertEqual(next.nextChange, at(17))
    }

    func testEveryChangeMovesOn() {
        let plan = [entry(eggs, today, .breakfast), typed("Apple", today, .snack), entry(beef, today), entry(salad, tomorrow)]
        var now = at(0)
        for _ in 0..<40 {
            let next = resolve(plan, ideas: [soup, eggs], now: now)
            XCTAssertGreaterThan(next.nextChange, now)
            now = next.nextChange
        }
        XCTAssertGreaterThan(now, at(0, day: 6))
    }

    // MARK: Another day

    func testAnyDayCanBeAsked() throws {
        let plan = [entry(soup, today), entry(salad, "2026-11-06")]
        let dishes = [soup.id: soup, salad.id: salad]
        func ask(_ day: Int) -> NextMeal { NextMeal.resolve(plan: plan, dishes: dishes, ideas: [beef], on: at(9, day: day), now: at(12), calendar: calendar) }
        XCTAssertEqual(ask(4), NextMeal.resolve(plan: plan, dishes: dishes, ideas: [beef], now: at(12), calendar: calendar))
        XCTAssertEqual(sittings(ask(6)).first?.when(calendar: calendar, locale: locale), "Friday")
        XCTAssertEqual(sittings(ask(6)).first?.start, at(17, 25, day: 6))
        XCTAssertEqual(try idea(ask(7)).question(calendar: calendar, locale: locale), "Cook on Saturday?")
    }

    // MARK: The week

    private func week(_ plan: [MealPlanEntry], hidden: Set<Meal> = []) -> MealWeek {
        MealWeek.resolve(plan: plan, dishes: Dictionary(uniqueKeysWithValues: [soup, salad, beef, eggs, bread, photo].map { ($0.id, $0) }), hiddenMeals: hidden,
                         now: at(12), calendar: calendar)
    }

    func testWeekStartsTodayAndNamesTheChosenDay() {
        let week = week([entry(salad, tomorrow, position: 1), entry(soup, tomorrow, position: 2), typed("Sandwich", tomorrow, .lunch)])
        XCTAssertEqual(week.title, "Dinners")
        XCTAssertEqual(week.days.map(\.key), (4...10).map { String(format: "2026-11-%02d", $0) })
        XCTAssertEqual(week.line(for: week.days[1], now: at(12), calendar: calendar, locale: locale), "Thursday, 35 min, with Soup. Lunch is planned too.")
    }

    func testTodaysLineSaysWhenToStart() {
        let week = week([entry(soup, today)])
        XCTAssertEqual(week.line(for: week.days[0], now: at(12), calendar: calendar, locale: locale), "Today, start around 5:00.")
    }

    func testLeftoversJoinTheDayBefore() {
        let week = week([entry(soup, today), entry(soup, tomorrow)])
        XCTAssertEqual(week.days.prefix(3).map(\.isLeftover), [false, true, false])
        XCTAssertEqual(week.days.prefix(3).map(\.carriesOver), [true, false, false])
    }

    func testWhichMealTheWeekShows() {
        XCTAssertEqual(week([typed("Sandwich", tomorrow, .lunch)]).title, "Lunches")
        XCTAssertEqual(week([typed("Sandwich", tomorrow, .lunch), entry(soup, tomorrow)]).title, "Dinners")
        XCTAssertEqual(week([typed("Sandwich", tomorrow, .lunch), entry(soup, tomorrow)], hidden: [.dinner]).title, "Lunches")
        XCTAssertEqual(week([]).title, "Dinners")
    }

    func testUnusedAfterFourWeeksWithoutAPlan() {
        XCTAssertTrue(week([]).isUnused)
        XCTAssertTrue(week([entry(soup, "2026-10-06")]).isUnused)
        XCTAssertFalse(week([entry(soup, "2026-10-07")]).isUnused)
        XCTAssertFalse(week([entry(soup, "2026-12-07")]).isUnused)
    }
}
