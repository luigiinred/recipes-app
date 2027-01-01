#if os(iOS)
import RecipeKit
import XCTest

final class DataSettingsUITests: XCTestCase {
    private var library: Library!

    override func setUpWithError() throws {
        continueAfterFailure = false
        library = Library(root: FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)"))
        for title in ["Eggrolls", "Eggrolls (1)", "Eggrolls (2)", "Chili"] {
            try library.recipes.save(Recipe(title: title, ingredients: [title == "Chili" ? "beans" : "1 lb chicken"], steps: ["Cook."]))
        }
    }

    override func tearDown() { try? FileManager.default.removeItem(at: library.root) }

    func testRemovingDuplicatesThenEverything() throws {
        let app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library.root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Kitchen"].buttons["More"].waitForExistence(timeout: 20))
        app.navigationBars["Kitchen"].buttons["More"].tap()
        let settings = app.buttons["Settings"].firstMatch
        XCTAssertTrue(settings.waitForExistence(timeout: 20))
        settings.tap()
        let data = app.buttons["Data & Developer"].firstMatch
        for _ in 0..<4 where !data.isHittable { app.swipeUp() }
        data.tap()

        app.buttons["Remove Duplicate Recipes"].firstMatch.tap()
        XCTAssertTrue(app.alerts["Remove Duplicates?"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.alerts.staticTexts.element(matching: NSPredicate(format: "label BEGINSWITH '2 extra copies'")).exists)
        app.alerts.buttons["Remove"].tap()
        XCTAssertTrue(app.alerts["Duplicates"].waitForExistence(timeout: 10))
        app.alerts.buttons["OK"].tap()
        XCTAssertEqual(try library.recipes.list().map(\.title), ["Chili", "Eggrolls"])

        app.buttons["Delete All Recipes"].firstMatch.tap()
        XCTAssertTrue(app.alerts["Delete All Recipes?"].waitForExistence(timeout: 5))
        app.alerts.buttons["Cancel"].tap()
        XCTAssertEqual(try library.recipes.list().count, 2)
        app.buttons["Delete All Recipes"].firstMatch.tap()
        app.alerts.buttons["Delete Everything"].tap()
        XCTAssertTrue(app.buttons["Delete All Recipes"].firstMatch.waitForExistence(timeout: 10))
        let empty = XCTNSPredicateExpectation(predicate: NSPredicate { [library] _, _ in (try? library!.recipes.list().isEmpty) == true }, object: nil)
        wait(for: [empty], timeout: 10)
    }
}
#endif
