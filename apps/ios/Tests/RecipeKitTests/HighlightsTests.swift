import XCTest
@testable import RecipeKit

final class HighlightsTests: XCTestCase {
    private var calendar = HighlightsTests.calendar("America/Denver")
    private let today = "2026-11-04", tomorrow = "2026-11-05"

    private static func calendar(_ zone: String) -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone)!
        return calendar
    }

    private func at(_ hour: Int, _ minute: Int = 0, day: Int = 4, month: Int = 11) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: month, day: day, hour: hour, minute: minute))!
    }

    private func recipe(_ title: String, minutes: Int? = 30, steps: [String] = ["Cook"], favorite: Bool = false, rating: Int? = nil,
                        queued: Date? = nil, made: Date? = nil) -> Recipe {
        Recipe(title: title, cookMinutes: minutes, ingredients: ["Salt"], steps: steps, isFavorite: favorite, rating: rating, wantToCook: queued != nil,
               queuedAt: queued, timeline: made.map { [TimelineEvent(date: $0)] } ?? [])
    }

    private func entry(_ recipe: Recipe, _ day: String, _ meal: Meal = .dinner) -> MealPlanEntry {
        MealPlanEntry(recipeID: recipe.id, title: recipe.title, day: day, meal: meal)
    }

    private func input(_ recipes: [Recipe], plan: [MealPlanEntry] = [], notes: [UpNextNote] = [], cooking: NextMeal.Cooking? = nil, opened: [UUID: Date] = [:],
                       off: Set<Highlights.Kind> = [], stars: Bool = false, hiddenMeals: Set<Meal> = [], now: Date) -> Highlights.Input {
        .init(recipes: recipes, plan: plan, upNext: UpNextItem.queue(recipes: recipes, notes: notes), cooking: cooking, opened: opened, off: off,
              ratingStyle: stars ? .stars : .favorites, hiddenMeals: hiddenMeals, now: now, calendar: calendar)
    }

    private func kinds(_ highlights: Highlights) -> [Highlights.Kind] { highlights.pages.map(\.kind) }
    private func titles(_ highlights: Highlights) -> [String?] { highlights.pages.map(\.dish?.title) }

    private func assertNoRepeats(_ highlights: Highlights, line: UInt = #line) {
        var ids = highlights.pages.filter { $0.kind != .now }.compactMap(\.dish?.id)
        if case .now(let next)? = highlights[.now]?.reason, case .idea(let idea) = next.moment { ids += idea.choices.map(\.id) } else { ids += [highlights[.now]?.dish?.id].compactMap(\.self) }
        XCTAssertEqual(ids.count, Set(ids).count, "\(titles(highlights))", line: line)
        XCTAssertLessThanOrEqual(highlights.pages.count, 5, line: line)
    }

    // MARK: The time table

    private struct Table {
        var shakshuka, soup, left, queued, again, idea: Recipe
        var all: [Recipe] { [shakshuka, soup, left, queued, again, idea] }
    }

    private func table(soupMade: Date? = nil) -> Table {
        Table(shakshuka: recipe("Shakshuka"), soup: recipe("Soup", minutes: 60, made: soupMade), left: recipe("Left", minutes: 22, steps: []),
              queued: recipe("Queued", minutes: 35, steps: [], queued: at(9, day: 14, month: 10)),
              again: recipe("Again", steps: [], favorite: true, made: at(18, day: 1, month: 10)), idea: recipe("Idea"))
    }

    private func check(_ expected: [Highlights.Kind], _ input: Highlights.Input, line: UInt = #line) -> Highlights {
        let highlights = Highlights.resolve(input)
        XCTAssertEqual(kinds(highlights), expected, line: line)
        assertNoRepeats(highlights, line: line)
        return highlights
    }

    func testPlannedMealsLeadUntilTheyAreDone() throws {
        let t = table(), dinner = entry(t.soup, today), yesterday = [t.left.id: at(20, day: 3)]
        let usual: [Highlights.Kind] = [.now, .leftOff, .upNext, .makeAgain]
        XCTAssertEqual(check(usual, input(t.all, plan: [entry(t.shakshuka, today, .breakfast), dinner], opened: yesterday, now: at(7, 10))).pages[0].dish?.title, "Shakshuka")
        XCTAssertEqual(check(usual, input(t.all, plan: [dinner], opened: yesterday, now: at(8))).pages[0].dish?.title, "Soup")
        XCTAssertEqual(check(usual, input(t.all, plan: [dinner], opened: [t.left.id: at(14)], now: at(15, 20))).pages[0].dish?.title, "Soup")
        _ = check(usual, input(t.all, plan: [dinner], opened: yesterday, now: at(18)))
        let asked = check(usual, input(t.all, plan: [dinner], opened: yesterday, now: at(19, 40)))
        guard case .now(let next) = asked.pages[0].reason, case .after = next.moment else { return XCTFail("\(asked)") }
    }

    func testCookingLeadsOnAnUnplannedDay() {
        let t = table(), cooking = NextMeal.Cooking(recipeID: t.soup.id, step: 2, lastActive: at(17, 55))
        let highlights = check([.now, .leftOff, .upNext, .makeAgain], input(t.all, cooking: cooking, opened: [t.left.id: at(17), t.soup.id: at(17, 30)], now: at(18)))
        XCTAssertEqual(titles(highlights), ["Soup", "Left", "Queued", "Again"])
    }

    func testNothingPlannedAsksAboutTonight() {
        let t = table()
        let highlights = check([.now, .leftOff, .upNext, .makeAgain], input(t.all, opened: [t.left.id: at(20, day: 3)], now: at(8)))
        guard case .now(let next) = highlights.pages[0].reason, case .idea = next.moment else { return XCTFail("\(highlights)") }
    }

    func testARecipeJustOpenedLeadsAnUnplannedDay() {
        let t = table()
        for (hour, minute, leads) in [(13, 30, Highlights.Kind.leftOff), (13, 29, .now)] {
            XCTAssertEqual(Highlights.resolve(input(t.all, opened: [t.left.id: at(hour, minute)], now: at(16, 30))).pages[0].kind, leads)
        }
        let highlights = check([.leftOff, .now, .upNext, .makeAgain], input(t.all, opened: [t.left.id: at(15, 30)], now: at(16, 30)))
        XCTAssertEqual(highlights.pages[0].reason, .leftOff(opened: at(15, 30)))
        XCTAssertEqual(highlights[.upNext]?.reason, .upNext(since: at(9, day: 14, month: 10)))
        XCTAssertEqual(highlights[.makeAgain]?.reason, .makeAgain(lastMade: at(18, day: 1, month: 10)))
    }

    func testTheIdeaLeavesAJustOpenedRecipeToItsOwnPage() {
        let soup = recipe("Soup", favorite: true), salad = recipe("Salad")
        XCTAssertEqual(titles(check([.leftOff, .now], input([soup, salad], opened: [soup.id: at(15)], now: at(16)))), ["Soup", "Salad"])
        XCTAssertEqual(titles(check([.now], input([soup], opened: [soup.id: at(15)], now: at(16)))), ["Soup"])
    }

    func testAfterDinnerSomethingElseLeads() {
        let t = table(soupMade: at(18, 30)), plan = [entry(t.soup, today), entry(t.shakshuka, tomorrow)]
        let highlights = check([.leftOff, .now, .upNext, .makeAgain], input(t.all, plan: plan, opened: [t.left.id: at(9)], now: at(21, 15)))
        XCTAssertEqual(highlights[.now]?.dish?.title, "Shakshuka")
        _ = check([.makeAgain, .now, .upNext], input(t.all, plan: plan, now: at(21, 15)))
        _ = check([.upNext, .now], input(t.all, plan: plan, off: [.makeAgain], now: at(21, 15)))
        _ = check([.now], input(t.all, plan: plan, off: [.makeAgain, .upNext], now: at(21, 15)))
    }

    func testTooLateForTonightWithNothingPlanned() {
        let t = table()
        _ = check([.makeAgain, .now, .upNext], input(t.all, now: at(21, 15)))
        _ = check([.leftOff, .now, .upNext, .makeAgain], input(t.all, opened: [t.left.id: at(20)], now: at(21, 15)))
    }

    func testASiteWouldLeadOnceTodayIsDone() {
        let all = Highlights.Kind.allCases, soup = NextMeal.Dish(id: UUID(), title: "Soup")
        func idea(_ days: Int) -> NextMeal.Moment { .idea(.init(choices: [.init(dish: soup)], meal: .dinner, day: today, eatAt: at(18), daysAway: days)) }
        XCTAssertEqual(Highlights.lead(among: all, now: idea(1), justOpened: true, hasPlanToday: true), .site)
        XCTAssertEqual(Highlights.lead(among: all, now: idea(1), justOpened: true, hasPlanToday: false), .leftOff)
        XCTAssertEqual(Highlights.lead(among: all, now: idea(0), justOpened: true, hasPlanToday: true), .leftOff)
        XCTAssertEqual(Highlights.lead(among: all, now: idea(0), justOpened: false, hasPlanToday: false), .now)
        let t = table()
        XCTAssertNil(Highlights.resolve(input(t.all, now: at(8)))[.site])
    }

    // MARK: What each page takes

    func testWhereYouLeftOff() {
        let old = recipe("Old", steps: []), cooked = recipe("Cooked", steps: [], made: at(12)), queued = recipe("Queued", steps: [], queued: at(9)),
            planned = recipe("Planned", steps: []), cookedBefore = recipe("Cooked before", steps: [], made: at(9)), fine = recipe("Fine", steps: [])
        let all = [old, cooked, queued, planned, cookedBefore, fine]
        var opened = [old.id: at(7, 59, day: 1), cooked.id: at(11), queued.id: at(15), planned.id: at(15), cookedBefore.id: at(10), fine.id: at(9, 30), UUID(): at(15)]
        func left() -> String? { Highlights.resolve(input(all, plan: [entry(planned, "2026-11-10")], opened: opened, now: at(16)))[.leftOff]?.dish?.title }
        XCTAssertEqual(left(), "Cooked before")
        opened[cookedBefore.id] = nil
        XCTAssertEqual(left(), "Fine")
        opened[fine.id] = at(16, 1, day: 1)
        XCTAssertEqual(left(), "Fine")
        opened[fine.id] = at(15, 59, day: 1)
        XCTAssertNil(left())
    }

    func testAnOpeningAheadOfTheClock() {
        let soup = recipe("Soup", steps: [])
        func reason(_ date: Date) -> Highlights.Reason? { Highlights.resolve(input([soup], opened: [soup.id: date], now: at(16)))[.leftOff]?.reason }
        XCTAssertEqual(reason(at(16, 5)), .leftOff(opened: at(16)))
        XCTAssertNil(reason(at(16, day: 9)))
    }

    func testUpNextSkipsNotesAndPlannedRecipes() {
        let first = recipe("First", steps: [], queued: at(9, day: 1)), second = recipe("Second", steps: [], queued: at(9, day: 2))
        let note = UpNextNote(title: "Eggs", queuedAt: at(9, day: 1, month: 1))
        func page(_ plan: [MealPlanEntry]) -> String? { Highlights.resolve(input([first, second], plan: plan, notes: [note], now: at(8)))[.upNext]?.dish?.title }
        XCTAssertEqual(page([entry(first, "2026-11-10")]), "Second")
        XCTAssertEqual(page([entry(second, "2026-11-10"), entry(first, "2026-11-11")]), "First")
        XCTAssertNil(page([entry(first, today), entry(second, tomorrow)]))
    }

    func testMakeAgain() {
        let heart = recipe("Heart", steps: [], favorite: true, made: at(23, day: 4, month: 10)), stars = recipe("Stars", steps: [], rating: 4, made: at(1, day: 3, month: 10)),
            three = recipe("Three", steps: [], rating: 3, made: at(1, day: 3, month: 9)), never = recipe("Never", steps: [], favorite: true, rating: 5)
        func page(stars isStars: Bool, day: Int) -> String? {
            Highlights.resolve(input([heart, stars, three, never], stars: isStars, now: at(0, 1, day: day)))[.makeAgain]?.dish?.title
        }
        XCTAssertNil(page(stars: false, day: 3))
        XCTAssertEqual(page(stars: false, day: 4), "Heart")
        XCTAssertEqual(page(stars: true, day: 4), "Stars")
    }

    // MARK: Small libraries

    func testSmallLibraries() {
        let empty = check([.now], input([], now: at(8)))
        XCTAssertNil(empty.pages[0].dish)
        let one = recipe("One", favorite: true, queued: at(9, day: 1), made: at(9, day: 1, month: 9))
        XCTAssertEqual(titles(check([.now], input([one], opened: [one.id: at(7)], now: at(8)))), ["One"])
        XCTAssertEqual(titles(check([.now], input([one], plan: [entry(one, "2026-11-07")], now: at(8)))), ["One"])
        _ = check([], input([one], off: Set(Highlights.Kind.allCases), now: at(8)))
    }

    func testNoRecipeHasSteps() {
        let a = recipe("A", steps: []), b = recipe("B", steps: [], queued: at(9, day: 1))
        XCTAssertEqual(titles(check([.now, .leftOff, .upNext], input([a, b], opened: [a.id: at(20, day: 3)], now: at(8)))), [nil, "A", "B"])
    }

    func testADeletedRecipeStillInThePlanOrHistory() {
        let gone = recipe("Gone", queued: at(9, day: 1)), cooking = NextMeal.Cooking(recipeID: gone.id, lastActive: at(8))
        var source = input([gone], cooking: cooking, opened: [gone.id: at(7)], now: at(8))
        source.recipes = []
        source.dishes = [:]
        XCTAssertEqual(titles(check([.now], source)), [nil])
    }

    func testAnotherNeverOffersADishFromAnotherPage() {
        let recipes = (0..<12).map { recipe("R\($0)", favorite: true, queued: $0 < 6 ? at(9, day: 1 + $0 % 3) : nil, made: at(9, day: 1 + $0, month: 9)) }
        for day in 1...30 {
            assertNoRepeats(Highlights.resolve(input(recipes, opened: [recipes[8].id: at(6, day: day), recipes[2].id: at(7, day: day)], now: at(8, day: day))))
        }
    }

    // MARK: Turns

    func testTurnsGoThroughTheBestFiveByDay() {
        let recipes = (0..<8).map { recipe("R\($0)", steps: [], queued: at(9, day: 1 + $0, month: 10)) }
        let picks = (1...10).map { day in Highlights.resolve(input(recipes, now: at(8, day: day)))[.upNext]!.dish!.title }
        XCTAssertEqual(Set(picks), ["R0", "R1", "R2", "R3", "R4"])
        XCTAssertEqual(Set(picks[..<5]).count, 5)
        XCTAssertEqual(Array(picks[..<5]), Array(picks[5...]))
    }

    func testTheSameAllDayAndNewAtMidnight() {
        let recipes = (0..<5).map { recipe("R\($0)", minutes: 20, favorite: true, made: at(9, day: 1 + $0, month: 9)) }
        func pages(_ date: Date) -> [String?] { titles(Highlights.resolve(input(recipes.shuffled(), now: date))) }
        XCTAssertEqual(pages(at(0)), pages(at(17)))
        XCTAssertEqual(pages(at(18, 1)), pages(at(23, 59)))
        XCTAssertNotEqual(pages(at(23, 59)), pages(at(23, 59).addingTimeInterval(60)))
    }

    func testTurnsMoveOnceADayAcrossClockChanges() {
        for (zone, month, day) in [("America/Denver", 3, 8), ("America/Denver", 11, 1), ("America/Santiago", 9, 6)] {
            calendar = Self.calendar(zone)
            let recipes = (0..<5).map { recipe("R\($0)", steps: [], queued: at(9, day: 1 + $0, month: 1)) }
            var picks: [String] = []
            var date = at(12, day: day - 1, month: month)
            for _ in 0..<56 {
                let pick = Highlights.resolve(input(recipes, now: date))[.upNext]!.dish!.title
                if picks.last != pick { picks.append(pick) }
                date += 3600
            }
            XCTAssertEqual(picks.count, 3, zone)
        }
    }

    func testTheDayFollowsTheTimeZone() {
        let soup = recipe("Soup"), now = at(23, 30)
        XCTAssertEqual(Highlights.resolve(input([soup], plan: [entry(soup, tomorrow, .breakfast)], opened: [soup.id: at(23)], now: now)).pages.count, 1)
        calendar = Self.calendar("Asia/Tokyo")
        guard case .now(let next)? = Highlights.resolve(input([soup], plan: [entry(soup, tomorrow)], now: now)).pages.first?.reason,
              case .planned(let sittings) = next.moment else { return XCTFail() }
        XCTAssertEqual(sittings[0].daysAway, 0)
    }

    // MARK: While someone is looking

    func testUpdatingKeepsTheOrder() {
        var t = table()
        let shown = Highlights.resolve(input(t.all, opened: [t.left.id: at(15, 30)], now: at(16, 30)))
        t.left.title = "Renamed"
        let later = shown.updated(input(t.all, opened: [t.left.id: at(16, 40), t.soup.id: at(19)], now: at(21)))
        XCTAssertEqual(kinds(later), kinds(shown))
        XCTAssertEqual(later.pages[0].dish?.title, "Renamed")
        XCTAssertEqual(later.pages[0].reason, .leftOff(opened: at(16, 40)))
        let dropped = shown.updated(input(t.all.filter { $0.id != t.left.id }, now: at(16, 31)))
        XCTAssertEqual(kinds(dropped), [.now, .upNext, .makeAgain])
    }

    func testUpdatingKeepsTheIdeaPastMidnight() {
        let recipes = (0..<5).map { recipe("R\($0)") }
        let shown = Highlights.resolve(input(recipes, now: at(23, 59)))
        XCTAssertEqual(shown.updated(input(recipes, now: at(0, 1, day: 5)))[.now]?.dish, shown[.now]?.dish)
    }

    func testPlanningAPageKeepsItUntilTheNextVisit() {
        var t = table()
        let before = entry(t.queued, "2026-11-20")
        let shown = Highlights.resolve(input(t.all, plan: [before], now: at(8)))
        XCTAssertNil(shown[.upNext]?.plannedFor)
        t.queued.wantToCook = false
        let source = input(t.all, plan: [before, entry(t.queued, "2026-11-06")], now: at(8, 1)), after = shown.updated(source)
        XCTAssertEqual(kinds(after), kinds(shown))
        XCTAssertEqual(after[.upNext]?.plannedFor, at(0, day: 6))
        XCTAssertEqual(after[.upNext]?.reason, shown[.upNext]?.reason)
        XCTAssertNil(after.updated(input(t.all, plan: [before], now: at(8, 2)))[.upNext]?.plannedFor)
        XCTAssertNil(Highlights.resolve(source)[.upNext])
    }

    func testCookingADishTakesItOffItsOwnPage() {
        let t = table(), shown = Highlights.resolve(input(t.all, now: at(8)))
        let cooking = shown.updated(input(t.all, cooking: .init(recipeID: t.queued.id, lastActive: at(8, 1)), now: at(8, 1)))
        XCTAssertEqual(titles(cooking), ["Queued", "Again"])
    }

    // MARK: Switches

    func testHiddenSectionsDecideUntilASwitchIsTouched() {
        XCTAssertEqual(Highlights.off(saved: nil, hiddenSections: ["upNext", "recent", "tags"]), [.upNext, .leftOff])
        XCTAssertEqual(Highlights.off(saved: nil, hiddenSections: ["favorites", "feeds"]), [.makeAgain, .site])
        XCTAssertEqual(Highlights.off(saved: "", hiddenSections: ["upNext"]), [])
        XCTAssertEqual(Highlights.off(saved: "makeAgain,future", hiddenSections: ["upNext"]), [.makeAgain])
        XCTAssertEqual(Highlights.off(saved: "", hiddenSections: ["today"]).count, 5)
        XCTAssertEqual(Highlights.saved([.upNext, .now]), "now,upNext")
    }

    func testWithoutTheNextMealTheRestKeepTheirOrder() {
        let t = table()
        _ = check([.leftOff, .upNext, .makeAgain], input(t.all, opened: [t.left.id: at(9)], off: [.now], now: at(21, 15)))
        _ = check([.upNext, .makeAgain], input(t.all, off: [.now], now: at(21, 15)))
    }

    // MARK: Size

    func testALargeLibraryIsQuick() {
        let recipes = (0..<5000).map { index in
            recipe("Recipe \(index)", favorite: index % 3 == 0, queued: index % 50 == 0 ? at(9, day: 1 + index % 28, month: 9) : nil,
                   made: index % 2 == 0 ? at(9, day: 1 + index % 28, month: 1 + index % 9) : nil)
        }
        let plan = (0..<1000).map { MealPlanEntry(recipeID: recipes[$0].id, title: "", day: String(format: "2026-%02d-%02d", 1 + $0 % 9, 1 + $0 % 28)) }
        let source = input(recipes, plan: plan, opened: [recipes[1].id: at(7)], now: at(8)), clock = ContinuousClock()
        let build = clock.measure { _ = input(recipes, plan: plan, now: at(8)) }
        let resolve = clock.measure { XCTAssertEqual(Highlights.resolve(source).pages.count, 4) }
        print("5,000 recipes: input \(build), resolve \(resolve)")
        XCTAssertLessThan(resolve, .seconds(1))
    }
}
