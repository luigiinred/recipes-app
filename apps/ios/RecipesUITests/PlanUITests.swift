import RecipeKit
import XCTest

final class PlanUITests: XCTestCase {
    private var root: URL!
    private var app: XCUIApplication!

    private var today: String { DayKey.string(from: Date(), calendar: .current) }

    override func setUpWithError() throws {
        continueAfterFailure = false
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        let library = Library(root: root)
        _ = try library.recipes.save(Recipe(title: "Queued Curry", ingredients: ["1 can chickpeas"], steps: ["Simmer."],
                                            wantToCook: true, queuedAt: Date(timeIntervalSince1970: 1)))
        _ = try library.recipes.save(Recipe(title: "Queued Chili", ingredients: ["1 can beans"], steps: ["Simmer."],
                                            wantToCook: true, queuedAt: Date(timeIntervalSince1970: 2)))
        _ = try library.recipes.save(Recipe(title: "Lentil Stew", ingredients: ["1 cup lentils"], steps: ["Stew."]))
    }

    private func launch(pinsComingDays: Bool = true, dinnerIsOver: Bool = false) {
        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES"]
        // Dinner just before or after now, so the time the tests run doesn't matter.
        app.launchArguments += ["-mealtimes", dinnerIsOver ? "dinner:0" : "dinner:1439"]
        // A launch argument outranks what the app saves, so it would hold the month button still.
        if pinsComingDays { app.launchArguments += ["-comingUpShowsMonth", "NO"] }
        app.launch()
        openPlan()
        XCTAssertTrue(element("board.upNext").waitForExistence(timeout: 15), "Plan opens with Up Next on the page")
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    private func openPlan() {
        #if os(macOS)
        XCTAssertTrue(app.staticTexts["Plan"].firstMatch.waitForExistence(timeout: 15))
        app.staticTexts["Plan"].firstMatch.click()
        #else
        let sidebar = element("sidebar")
        if !isPhone, sidebar.waitForExistence(timeout: 15) { return sidebar.staticTexts["Plan"].firstMatch.tap() }
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Plan")).firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 15))
        tile.tap()
        #endif
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private var isPhone: Bool {
        #if os(iOS)
        UIDevice.current.userInterfaceIdiom == .phone
        #else
        false
        #endif
    }

    private func card(_ title: String, in column: String) -> XCUIElement {
        element(column).descendants(matching: .any)["board.card.\(title)"].firstMatch
    }

    private func drag(_ source: XCUIElement, onto target: XCUIElement, hold: TimeInterval = 0.5) {
        XCTAssertTrue(source.waitForExistence(timeout: 5), "\(source) exists")
        XCTAssertTrue(target.waitForExistence(timeout: 5), "\(target) exists")
        let window = app.windows.firstMatch.frame
        let origin = app.windows.firstMatch.coordinate(withNormalizedOffset: .zero)
        func point(_ frame: CGRect, y: CGFloat) -> XCUICoordinate {
            let visible = frame.intersection(window)
            return origin.withOffset(CGVector(dx: visible.midX - window.minX, dy: y - window.minY))
        }
        let from = point(source.frame, y: source.frame.midY)
        let to = point(target.frame, y: target.frame.minY + min(target.frame.height * 0.3, 200))
        #if os(macOS)
        from.click(forDuration: 0.6, thenDragTo: to)
        #else
        from.press(forDuration: hold, thenDragTo: to, withVelocity: .default, thenHoldForDuration: 0.6)
        #endif
    }

    private func waitFor(_ condition: @escaping () throws -> Bool, _ message: String) {
        let deadline = Date().addingTimeInterval(8)
        while Date() < deadline {
            if (try? condition()) == true { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.25))
        }
        XCTFail(message)
    }

    private func recipe(_ title: String) throws -> Recipe? { try Library(root: root).recipes.list().first { $0.title == title } }
    private func plan() throws -> [MealPlanEntry] { try Library(root: root).mealPlan.list() }

    func testAddingToADayUsesTheAddSearch() throws {
        launch()
        let add = app.buttons["board.add.\(today)"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        add.tap()
        let field = app.searchFields["Search recipes or type a meal"]
        XCTAssertTrue(field.waitForExistence(timeout: 5), "a day's add opens the same search as Up Next")
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText("Lentil")
        let row = app.buttons["add.row.Lentil Stew"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 3))
        row.tap()
        waitFor({ try self.plan().contains { $0.title == "Lentil Stew" && $0.recipeID != nil && $0.day == self.today } }, "the picked recipe is planned today")
    }

    func testTypingWordsAndPressingReturnAddsThemToUpNext() throws {
        launch()
        press(app.buttons["board.add.upNext"].firstMatch)
        let field = app.searchFields["Search recipes or type a meal"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText("Takeout tacos\n")
        waitFor({ try Library(root: self.root).upNextNotes.list().contains { $0.title == "Takeout tacos" } }, "the words join Up Next as they are")
        XCTAssertTrue(card("Takeout tacos", in: "board.upNext").waitForExistence(timeout: 5))
    }

    private func day(_ offset: Int) -> String {
        DayKey.string(from: Calendar.current.date(byAdding: .day, value: offset, to: Date())!, calendar: .current)
    }

    func testOneTapPlansTheNextOpenNightAndCanBeUndone() throws {
        try Library(root: root).mealPlan.save(MealPlanEntry(title: "Toast", day: today, meal: .dinner))
        launch()
        press(app.buttons["board.plan.Queued Curry"].firstMatch)
        waitFor({ try self.plan().contains { $0.title == "Queued Curry" && $0.day == self.day(1) && $0.meal == .dinner } }, "the dish takes tomorrow's dinner")
        press(app.buttons["Undo"].firstMatch)
        waitFor({ try !self.plan().contains { $0.title == "Queued Curry" } && self.recipe("Queued Curry")?.wantToCook == true }, "and goes back to Up Next")
    }

    func testFreeDaysOpenToShowEachOne() throws {
        launch()
        let folded = app.buttons["board.free.\(day(1))"].firstMatch
        XCTAssertTrue(folded.waitForExistence(timeout: 5))
        press(folded)
        press(app.buttons["board.add.\(day(2))"].firstMatch)
        XCTAssertTrue(app.searchFields["Search recipes or type a meal"].waitForExistence(timeout: 5), "each day can take a meal of its own")
    }

    func testOnceDinnerIsOverTomorrowIsOffered() throws {
        launch(dinnerIsOver: true)
        XCTAssertTrue(app.buttons["board.add.\(day(1))"].firstMatch.waitForExistence(timeout: 5), "tomorrow stands apart from the folded days")
        press(app.buttons["board.plan.Queued Curry"].firstMatch)
        waitFor({ try self.plan().contains { $0.title == "Queued Curry" && $0.day == self.day(1) } }, "and takes the next dish")
    }

    #if os(iOS)
    func testLeftoversCanBeRemovedOnTheirOwn() throws {
        let stew = try XCTUnwrap(recipe("Lentil Stew"))
        for offset in 0...1 { try Library(root: root).mealPlan.save(MealPlanEntry(recipeID: stew.id, title: stew.title, day: day(offset), meal: .dinner)) }
        launch()
        let joined = card("Lentil Stew", in: "board.day.\(today)")
        XCTAssertTrue(joined.waitForExistence(timeout: 5))
        joined.press(forDuration: 1.2)
        press(app.buttons["Remove Leftovers"].firstMatch)
        waitFor({ try self.plan().map(\.day) == [self.today] }, "only the day it's cooked stays")
        press(app.buttons["Undo"].firstMatch)
        waitFor({ try self.plan().count == 2 }, "and they come back")
    }
    #endif

    func testTheMonthAddsToAnyDay() throws {
        launch(pinsComingDays: false)
        let first = Calendar.current.dateInterval(of: .month, for: Date())!.start
        let key = DayKey.string(from: first, calendar: .current)
        if !element("board.pill.\(key)").exists { press(element("board.month")) }
        press(app.buttons["board.pill.\(key)"].firstMatch)
        XCTAssertTrue(element("board.day.\(key)").waitForExistence(timeout: 5), "the picked day shows under the month")
        press(element("board.month"))
        XCTAssertTrue(element("board.pill.\(key)").waitForNonExistence(timeout: 5), "the same button goes back to the coming days")
    }

    func testTheMonthOpensAtItsTop() throws {
        launch(pinsComingDays: false)
        let key = DayKey.string(from: Calendar.current.dateInterval(of: .month, for: Date())!.start, calendar: .current)
        if element("board.pill.\(key)").exists { press(element("board.month")) }
        app.swipeUp()
        press(element("board.month"))
        let first = element("board.pill.\(key)")
        XCTAssertTrue(first.waitForExistence(timeout: 5))
        expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: first)
        waitForExpectations(timeout: 5)
    }

    func testMadeItLogsAndUnlogsAPlannedMeal() throws {
        let curry = try XCTUnwrap(recipe("Lentil Stew"))
        try Library(root: root).mealPlan.save(MealPlanEntry(recipeID: curry.id, title: curry.title, day: today, meal: .dinner))
        launch()
        let made = app.buttons["board.made.Lentil Stew"].firstMatch
        XCTAssertTrue(made.waitForExistence(timeout: 5))
        press(made)
        waitFor({ try self.recipe("Lentil Stew")?.timeline.count == 1 }, "checking it off logs it")
        press(made)
        waitFor({ try self.recipe("Lentil Stew")?.timeline.isEmpty == true }, "and checking again takes that back")
    }

    func testDraggingAnUpNextCardOntoADayPlansItAndDequeuesIt() throws {
        launch()
        drag(card("Queued Curry", in: "board.upNext"), onto: element("board.day.\(today)"))
        waitFor({ try self.plan().contains { $0.title == "Queued Curry" } && self.recipe("Queued Curry")?.wantToCook == false },
                "Queued Curry moves from Up Next to today")
        XCTAssertTrue(card("Queued Curry", in: "board.day.\(today)").waitForExistence(timeout: 5))
    }

    func testDraggingAPlannedMealBackToUpNextUnplansIt() throws {
        launch()
        drag(card("Queued Curry", in: "board.upNext"), onto: element("board.day.\(today)"))
        waitFor({ try !self.plan().isEmpty }, "Queued Curry is planned first")
        drag(card("Queued Curry", in: "board.day.\(today)"), onto: element("board.upNext"))
        waitFor({ try self.plan().isEmpty && self.recipe("Queued Curry")?.wantToCook == true }, "Queued Curry goes back to Up Next; plan: \((try? plan().map { "\($0.title) \($0.day)" }) ?? []), queued: \((try? recipe("Queued Curry")?.wantToCook) ?? nil)")
    }

    func testDraggingAnUpNextCardOntoAnotherMovesItAhead() throws {
        launch()
        drag(card("Queued Curry", in: "board.upNext"), onto: card("Queued Chili", in: "board.upNext"))
        waitFor({
            let chili = try self.recipe("Queued Chili")?.queuedAt ?? .distantFuture
            let curry = try self.recipe("Queued Curry")?.queuedAt ?? .distantPast
            return curry > chili
        }, "Queued Curry moves ahead of Queued Chili")
    }

    func testRemovingFromUpNextCanBeUndone() throws {
        launch()
        let curry = card("Queued Curry", in: "board.upNext")
        XCTAssertTrue(curry.waitForExistence(timeout: 5))
        #if os(macOS)
        curry.rightClick()
        app.menuItems["Remove from Up Next"].firstMatch.click()
        #else
        curry.press(forDuration: 1.2)
        app.buttons["Remove from Up Next"].firstMatch.tap()
        #endif
        waitFor({ try self.recipe("Queued Curry")?.wantToCook == false }, "Queued Curry leaves Up Next")
        press(app.buttons["Undo"].firstMatch)
        waitFor({ try self.recipe("Queued Curry")?.queuedAt == Date(timeIntervalSince1970: 1) }, "Queued Curry goes back where it was")
    }

    private func press(_ element: XCUIElement) {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element) exists")
        #if os(macOS)
        element.click()
        #else
        element.tap()
        #endif
    }
}

extension PlanUITests {
    func testDraggingAMealOntoTheDaysDishMovesItAhead() throws {
        let plan = Library(root: root).mealPlan
        try plan.save(MealPlanEntry(title: "Toast", day: today, meal: .dinner, position: 0))
        try plan.save(MealPlanEntry(title: "Soup", day: today, meal: .breakfast, position: 0))
        launch()
        // Long enough to lift it, and short of opening its menu.
        drag(card("Soup", in: "board.day.\(today)"), onto: card("Toast", in: "board.day.\(today)"), hold: 0.65)
        waitFor({
            let meals = try self.plan().filter { $0.meal == .dinner }.sorted(by: MealPlanEntry.dayOrder)
            return meals.map(\.title) == ["Soup", "Toast"]
        }, "Soup moves to dinner, ahead of Toast")
    }

    func testADayWithoutDinnerOffersIt() throws {
        try Library(root: root).mealPlan.save(MealPlanEntry(title: "Toast", day: day(1), meal: .breakfast))
        launch()
        press(app.buttons["board.add.\(day(1)).dinner"].firstMatch)
        let field = app.searchFields["Search recipes or type a meal"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertTrue(app.keyboards.firstMatch.waitForExistence(timeout: 5))
        field.typeText("Lentil")
        press(app.buttons["add.row.Lentil Stew"].firstMatch)
        waitFor({ try self.plan().contains { $0.title == "Lentil Stew" && $0.meal == .dinner && $0.day == self.day(1) } }, "the recipe is planned for that dinner")
    }
}
