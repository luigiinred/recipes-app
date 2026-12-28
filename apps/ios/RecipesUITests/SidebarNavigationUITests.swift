#if os(macOS)
import RecipeKit
import XCTest

final class SidebarNavigationUITests: XCTestCase {
    private var library: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        library = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        let recipes = Library(root: library).recipes
        _ = try recipes.save(Recipe(title: "Test Shakshuka", ingredients: ["2 eggs"], steps: ["Cook."], tags: ["Breakfast"]))
        _ = try recipes.save(Recipe(title: "Test Carbonara", ingredients: ["1 egg"], steps: ["Cook."], tags: ["Dinner/Pasta"]))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: library)
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES", "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        XCTAssertTrue(element(app, "Test Shakshuka").waitForExistence(timeout: 15), "the Kitchen should show the recipe")
        return app
    }

    private func element(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@ OR value BEGINSWITH %@", label, label)).firstMatch
    }

    private func page(_ app: XCUIApplication, _ name: String) -> XCUIElement {
        app.outlines["sidebar"].staticTexts[name].firstMatch
    }

    func testSidebarItemsSwitchPages() {
        let app = launch()

        page(app, "Plan").click()
        XCTAssertTrue(app.descendants(matching: .any)["board.upNext"].firstMatch.waitForExistence(timeout: 10), "Plan page should open on the board")

        page(app, "Groceries").click()
        XCTAssertTrue(app.textFields["Add item"].firstMatch.waitForExistence(timeout: 10), "Groceries page should show the add field")

        page(app, "Kitchen").click()
        XCTAssertTrue(element(app, "Test Shakshuka").waitForExistence(timeout: 10), "the Kitchen should list recipes again")
        XCTAssertFalse(page(app, "Breakfast").exists, "tags stay out of the sidebar")
    }

    func testClickingATagTileShowsItsRecipes() {
        let app = launch()

        element(app, "Dinner").click()
        XCTAssertTrue(element(app, "Test Carbonara").waitForExistence(timeout: 10), "a parent tag should list its children's recipes")
        XCTAssertFalse(element(app, "Test Shakshuka").waitForExistence(timeout: 2), "Dinner should hide other recipes")

        element(app, "Pasta").click()
        XCTAssertTrue(element(app, "Test Carbonara").waitForExistence(timeout: 10), "a subtag should list its recipe")

        page(app, "Kitchen").click()
        XCTAssertTrue(element(app, "Test Shakshuka").waitForExistence(timeout: 10), "clicking Kitchen again goes back to its top")
    }
}
#endif
