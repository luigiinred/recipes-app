#if os(iOS)
import RecipeKit
import XCTest

final class IPadSidebarUITests: XCTestCase {
    private var root: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        // Landscape puts the tags below the fold.
        XCUIDevice.shared.orientation = .portrait
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        let recipes = Library(root: root).recipes
        for (title, tag) in [("Pancakes", "Breakfast"), ("Carbonara", "Dinner/Pasta"), ("Brownies", "Sweets")] {
            _ = try recipes.save(Recipe(title: title, ingredients: ["1 egg"], steps: ["Cook."], tags: [tag]))
        }
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: root)
    }

    func testSidebarListsOnlyThePages() throws {
        let app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES"]
        app.launch()
        try XCTSkipUnless(app.windows.firstMatch.frame.width > 700, "needs an iPad-sized window")

        let sidebar = app.descendants(matching: .any)["sidebar"].firstMatch
        XCTAssertTrue(sidebar.waitForExistence(timeout: 15))
        for name in ["Kitchen", "Discover", "Plan", "Groceries", "Settings"] {
            XCTAssertTrue(sidebar.staticTexts[name].firstMatch.exists, "\(name) is in the sidebar")
        }
        XCTAssertFalse(sidebar.staticTexts["Breakfast"].exists, "tags stay in the Kitchen")

        sidebar.staticTexts["Groceries"].firstMatch.tap()
        XCTAssertTrue(app.textFields["Add item"].firstMatch.waitForExistence(timeout: 10), "Groceries opens beside the sidebar")

        sidebar.staticTexts["Kitchen"].firstMatch.tap()
        let breakfast = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Breakfast'")).firstMatch
        XCTAssertTrue(breakfast.waitForExistence(timeout: 10))
        breakfast.tap()
        XCTAssertTrue(app.staticTexts["Pancakes"].firstMatch.waitForExistence(timeout: 10), "a tag tile opens its recipes")
        XCTAssertFalse(app.staticTexts["Brownies"].firstMatch.exists, "and only its recipes")

        sidebar.staticTexts["Kitchen"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Brownies"].firstMatch.waitForExistence(timeout: 10), "tapping Kitchen again goes back to its top")
    }
}
#endif
