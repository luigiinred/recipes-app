#if os(iOS)
import RecipeKit
import XCTest

final class TimerStartUITests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    func testATimerWaitsForStart() throws {
        let library = Library(root: root)
        let soup = try library.recipes.save(Recipe(title: "Tomato Soup", ingredients: ["4 tomatoes"], steps: ["Simmer for 10 minutes."]))
        try library.mealPlan.save(MealPlanEntry(recipeID: soup.id, title: soup.title, day: DayKey.string(from: Date()), meal: .dinner))
        let app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES", "-mealtimes", "dinner:1439"]
        addUIInterruptionMonitor(withDescription: "alarms") { alert in
            alert.buttons.allElementsBoundByIndex.last?.tap()
            return true
        }
        app.launch()
        let cook = app.buttons["Cook"].firstMatch
        XCTAssertTrue(cook.waitForExistence(timeout: 20))
        cook.tap()
        let time = app.links.matching(NSPredicate(format: "label CONTAINS 'minutes'")).firstMatch
        XCTAssertTrue(time.waitForExistence(timeout: 10))
        time.tap()
        let start = app.buttons["Start Timer"].firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Cancel Timer"].exists)
        app.buttons["Add 1 minute"].firstMatch.tap()
        let dial = app.descendants(matching: .any)["Timer"].firstMatch
        XCTAssertEqual(dial.value as? String, "11 minutes, not started")
        start.tap()
        XCTAssertTrue(app.buttons["Cancel Timer"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(start.exists)
    }
}
#endif
