#if os(iOS)
import RecipeKit
import XCTest

final class KitchenUITests: XCTestCase {
    private var root: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        let library = Library(root: root)
        let soup = try library.recipes.save(Recipe(title: "Tomato Soup", ingredients: ["4 tomatoes"], steps: ["Simmer."]))
        _ = try library.recipes.save(Recipe(title: "Lentil Salad", ingredients: ["1 cup lentils"], steps: ["Toss."], wantToCook: true, queuedAt: Date(timeIntervalSince1970: 1)))
        var bread = Recipe(title: "Banana Bread", ingredients: ["3 bananas"], steps: ["Bake."], isFavorite: true)
        bread.timeline = [TimelineEvent(date: Date(timeIntervalSinceNow: -60 * 86_400))]
        _ = try library.recipes.save(bread)
        let today = DayKey.string(from: Date())
        try library.mealPlan.save(MealPlanEntry(recipeID: soup.id, title: soup.title, day: today, meal: .dinner))
        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES", "-recentlyViewed", "",
                                "-mealtimes", "dinner:1439"]
        if !name.contains("Itself") { app.launchArguments += ["-kitchenTurnsItself", "NO"] }
        app.launch()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private var dots: XCUIElement { app.descendants(matching: .any)["kitchen.pages"].firstMatch }

    private func waitForPage(_ text: String, within seconds: TimeInterval = 5) {
        let isThere = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value CONTAINS %@", text), object: dots)
        XCTAssertEqual(XCTWaiter().wait(for: [isThere], timeout: seconds), .completed, "\(text), not \(String(describing: dots.value))")
    }

    func testSwipingTheTopKeepsItsPlace() {
        XCTAssertTrue(dots.waitForExistence(timeout: 20))
        waitForPage("Page 1 of 3")
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.2))
        func swipe(_ dx: CGFloat) { top.press(forDuration: 0.01, thenDragTo: top.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0) }
        swipe(-app.frame.width * 0.6)
        waitForPage("Page 2 of 3, Up Next")
        app.buttons["Lentil Salad"].firstMatch.tap()
        let back = app.buttons["BackButton"].firstMatch
        XCTAssertTrue(app.staticTexts["Toss."].firstMatch.waitForExistence(timeout: 10))
        back.tap()
        waitForPage("Page 2 of 3, Up Next")
        swipe(-app.frame.width * 0.6)
        waitForPage("Page 3 of 3, Make It Again")
    }

    func testSwipingPastTheLastPageComesAroundToTheFirst() {
        XCTAssertTrue(dots.waitForExistence(timeout: 20))
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.2))
        for page in ["Page 2 of 3", "Page 3 of 3", "Page 1 of 3", "Page 2 of 3"] {
            top.press(forDuration: 0.01, thenDragTo: top.withOffset(CGVector(dx: -app.frame.width * 0.6, dy: 0)), withVelocity: .fast, thenHoldForDuration: 0)
            waitForPage(page)
            sleep(1)
        }
    }

    func testTheTopTurnsItselfAndComesAround() {
        XCTAssertTrue(dots.waitForExistence(timeout: 20))
        for page in ["Page 2 of 3", "Page 3 of 3", "Page 1 of 3", "Page 2 of 3"] { waitForPage(page, within: 12) }
    }

    func testRefreshingKeepsThePage() {
        XCTAssertTrue(dots.waitForExistence(timeout: 20))
        dots.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        waitForPage("Page 2 of 3")
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.2))
        top.press(forDuration: 0.05, thenDragTo: top.withOffset(CGVector(dx: 0, dy: 480)), withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(3)
        waitForPage("Page 2 of 3")
    }

    func testScrollingFromTheTopKeepsThePage() {
        XCTAssertTrue(dots.waitForExistence(timeout: 20))
        waitForPage("Page 1 of 3")
        let y = dots.frame.minY
        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.25))
        top.press(forDuration: 0.01, thenDragTo: top.withOffset(CGVector(dx: 30, dy: -150)), withVelocity: .slow, thenHoldForDuration: 0.1)
        XCTAssertLessThan(dots.frame.minY, y - 60)
        waitForPage("Page 1 of 3")
    }

    func testTappingBesideTheDotsTurnsThePage() {
        XCTAssertTrue(dots.waitForExistence(timeout: 20))
        XCTAssertLessThan(dots.frame.width, 150)
        dots.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
        waitForPage("Page 2 of 3")
        dots.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        waitForPage("Page 1 of 3")
    }

    func testALookAtCookModeLeavesTheNextMealOnTop() {
        XCTAssertTrue(dots.waitForExistence(timeout: 20))
        app.buttons["Cook"].firstMatch.tap()
        let close = app.buttons["Close Cook Mode"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 10))
        close.tap()
        XCTAssertTrue(app.staticTexts["Tonight"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["Cooking Now"].exists)
    }

    func testTheLastRowScrollsClearOfTheButtons() throws {
        XCTAssertTrue(dots.waitForExistence(timeout: 20))
        try XCTSkipUnless(app.frame.width < 500, "the buttons are at the foot only on iPhone")
        let add = app.buttons["Add Recipe"].firstMatch
        for _ in 0..<8 { app.swipeUp(velocity: .fast) }
        let lowest = ["Tomato Soup", "Lentil Salad", "Banana Bread"].flatMap { title in
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", title)).allElementsBoundByIndex.map(\.frame.maxY)
        }.max() ?? .infinity
        XCTAssertLessThanOrEqual(lowest, add.frame.minY + 1)
    }
}
#endif
