#if os(iOS)
import RecipeKit
import XCTest

final class ScaleUITests: XCTestCase {
    private var library: URL!
    private var cakeID: UUID!

    override func setUpWithError() throws {
        continueAfterFailure = false
        library = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        cakeID = try Library(root: library).recipes.save(Recipe(
            title: "Too Much Chocolate Cake", servings: 12,
            ingredients: ["1 (18.25 ounce) package devil's food cake mix", "1 cup sour cream", "1 to 2 oz cocoa", "4 eggs"],
            steps: ["Bake."], tags: ["Dessert"]
        )).id
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: library)
    }

    private func launch() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library.path
        app.launchEnvironment["RECIPES_OPEN_URL"] = "recipes://recipe/\(cakeID.uuidString.lowercased())"
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES"]
        app.launch()
        return app
    }

    func testScalingTheRecipeChangesTheIngredients() {
        let app = launch()
        XCTAssertTrue(app.staticTexts["Servings"].waitForExistence(timeout: 30))

        app.buttons["Scale recipe"].firstMatch.tap()
        app.buttons["2×"].firstMatch.tap()
        sleep(1)
        XCTAssertTrue(app.staticTexts["24"].exists, "servings double")
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '2 packages'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '2-4 oz'")).firstMatch.exists)
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS '8 eggs'")).firstMatch.exists)
    }
}
#endif
