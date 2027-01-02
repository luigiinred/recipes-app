#if os(iOS)
import RecipeKit
import XCTest

final class RatingCardUITests: XCTestCase {
    private var root: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        let library = Library(root: root)
        let soup = try library.recipes.save(Recipe(title: "Tomato Soup", ingredients: ["4 tomatoes"], steps: ["Simmer for 10 minutes."]))
        try library.mealPlan.save(MealPlanEntry(recipeID: soup.id, title: soup.title, day: DayKey.string(from: Date()), meal: .dinner))
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    /// What these launches save would put the card in the way of other tests.
    override class func tearDown() {
        let ask = try? JSONEncoder().encode(RatingAsk(firstUsed: Date()))
        let app = XCUIApplication()
        app.launchArguments = ["-onboardingCompleted", "YES", "-ratingAsk", "<" + (ask ?? Data()).map { String(format: "%02x", $0) }.joined() + ">"]
        app.launchEnvironment["RECIPES_DIR"] = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)").path
        app.launch()
        app.terminate()
        super.tearDown()
    }

    /// As if the app was first used this many days ago.
    private func launch(daysAgo: Int, extra: [String] = []) throws {
        let ask = RatingAsk(firstUsed: Date(timeIntervalSinceNow: -Double(daysAgo) * 86_400))
        // Launch arguments are read as property lists, where this is how data is written.
        let saved = "<" + (try JSONEncoder().encode(ask)).map { String(format: "%02x", $0) }.joined() + ">"
        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = root.path
        app.launchArguments = ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-mealtimes", "dinner:1439", "-kitchenTurnsItself", "NO",
                               "-ratingAsk", saved] + extra
        app.launch()
        XCTAssertTrue(app.buttons["Cook"].firstMatch.waitForExistence(timeout: 20))
    }

    private var title: XCUIElement { app.staticTexts["Help Support Development"].firstMatch }

    func testTheDishStaysPutWithTheCardUnderIt() throws {
        try launch(daysAgo: 2)
        sleep(2)
        XCTAssertFalse(title.exists, "nothing for the first three days")
        let cook = app.buttons["Cook"].firstMatch.frame, change = app.buttons["Change"].firstMatch.frame
        app.terminate()
        try launch(daysAgo: 4)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Cook"].firstMatch.frame, cook)
        XCTAssertEqual(app.buttons["Change"].firstMatch.frame, change)
        XCTAssertGreaterThan(title.frame.minY, cook.maxY)
        app.buttons["Close"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 5))
        XCTAssertEqual(app.buttons["Cook"].firstMatch.frame, cook)
    }

    func testCancelingTheShareSheetLeavesTheCard() throws {
        try launch(daysAgo: 4)
        let share = app.buttons["Share the App"].firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 5))
        share.tap()
        let sheet = app.otherElements["ActivityListView"].firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 15))
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.15)).tap()
        XCTAssertTrue(sheet.waitForNonExistence(timeout: 10))
        XCTAssertTrue(title.exists)
        XCTAssertTrue(share.exists)
    }

    func testRateOpensApplesDialogOverAPlainThankYou() throws {
        try launch(daysAgo: 4)
        app.buttons["Rate the App"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Thank you"].firstMatch.waitForExistence(timeout: 5))
        let notNow = app.buttons["Not Now"].firstMatch
        XCTAssertTrue(notNow.waitForExistence(timeout: 20))
        notNow.tap()
        XCTAssertTrue(notNow.waitForNonExistence(timeout: 10))
        sleep(3)
        XCTAssertTrue(app.staticTexts["Thank you"].firstMatch.exists)
        XCTAssertFalse(app.buttons["Open the App Store"].exists, "it did open")
    }

    func testATimerKeepsTheCardAway() throws {
        try launch(daysAgo: 4)
        XCTAssertTrue(title.waitForExistence(timeout: 5))
        app.buttons["Cook"].firstMatch.tap()
        XCTAssertTrue(title.waitForNonExistence(timeout: 10))
    }

    func testReachableAtTheLargestTextSize() throws {
        try launch(daysAgo: 4, extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        for name in ["Rate the App", "Share the App", "Close"] {
            let button = app.buttons[name].firstMatch
            for _ in 0..<8 where !button.isHittable { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(button.isHittable, name)
            XCTAssertGreaterThanOrEqual(button.frame.height, 44, name)
            app.swipeDown(velocity: .fast)
            app.swipeDown(velocity: .fast)
        }
    }
}
#endif
