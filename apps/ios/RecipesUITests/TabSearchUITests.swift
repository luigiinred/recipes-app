#if os(iOS)
import RecipeKit
import XCTest

final class TabSearchUITests: XCTestCase {
    private var library: URL!

    override func setUpWithError() throws {
        continueAfterFailure = false
        library = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        let recipes = Library(root: library).recipes
        _ = try recipes.save(Recipe(title: "Test Shakshuka", ingredients: ["2 eggs"], steps: ["Cook."]))
        _ = try recipes.save(Recipe(title: "Roasted Soup", ingredients: ["1 tomato"], steps: ["Roast."]))
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: library)
    }

    private func launch(_ arguments: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES"] + arguments
        app.launch()
        return app
    }

    func testHomeSearchesFromTheBottom() {
        let app = launch()
        let search = app.buttons["Search"].firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 15), "Home has a search button at the bottom")
        shot("home")
        search.tap()
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText("shak")
        XCTAssertTrue(app.staticTexts["Test Shakshuka"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Roasted Soup"].waitForNonExistence(timeout: 5), "results should be filtered by the query")
    }

    private func shot(_ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["TAB_SHOTS"] else { return }
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent(name + ".png"))
    }
}
#endif
