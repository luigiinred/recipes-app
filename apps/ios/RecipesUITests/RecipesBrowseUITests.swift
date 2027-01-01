#if os(iOS)
import RecipeKit
import XCTest

final class RecipesBrowseUITests: XCTestCase {
    private var library: URL!
    private var pieID: UUID!
    private let shots = "/private/tmp/claude-501/browse"

    override func setUpWithError() throws {
        continueAfterFailure = false
        library = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        let recipes = Library(root: library).recipes
        _ = try recipes.save(Recipe(title: "Chocolate Chip Cookies", ingredients: ["2 cups flour"], steps: ["Bake."], tags: ["Dessert/Cookies"]))
        _ = try recipes.save(Recipe(title: "Oatmeal Cookies", ingredients: ["1 cup oats"], steps: ["Bake."], tags: ["Dessert/Cookies"]))
        pieID = try recipes.save(Recipe(title: "Apple Pie", ingredients: ["6 apples"], steps: ["Bake."], tags: ["Dessert"])).id
        _ = try recipes.save(Recipe(title: "Black Bean Chili", ingredients: ["1 can beans"], steps: ["Simmer."], tags: ["Vegetarian", "Dinner"], isFavorite: true))
        try? FileManager.default.createDirectory(atPath: shots, withIntermediateDirectories: true)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: library)
    }

    private func tile(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    private func gone(_ element: XCUIElement) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        return XCTWaiter().wait(for: [expectation], timeout: 5) == .completed
    }

    private func shot(_ app: XCUIApplication, _ name: String) {
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(shots)/\(name).png"))
    }

    /// The page under the sheet has shelves of the same names.
    private func inSheet(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.collectionViews.containing(.button, identifier: "Vegetarian").buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    func testTheFilterSheetNarrowsRecipes() {
        let app = openAllRecipes()
        XCTAssertTrue(app.staticTexts["Apple Pie"].waitForExistence(timeout: 5))
        app.buttons["More"].firstMatch.tap()
        tile(app, "All Filters").tap()
        XCTAssertTrue(app.buttons["Show 4 Recipes"].waitForExistence(timeout: 5), "the sheet shows how many recipes are left")
        inSheet(app, "Dessert, 3 recipes").tap()
        XCTAssertTrue(app.buttons["Show 3 Recipes"].waitForExistence(timeout: 5))
        XCTAssertTrue(inSheet(app, "Cookies, 2 recipes").waitForExistence(timeout: 5), "choosing a tag shows its subtags")
        inSheet(app, "Cookies, 2 recipes").tap()
        XCTAssertTrue(app.buttons["Show 2 Recipes"].waitForExistence(timeout: 5))
        shot(app, "3-filters")
        let favorites = app.switches["Favorites"].firstMatch
        for _ in 0..<4 where !favorites.isHittable { app.swipeUp(velocity: .slow) }
        favorites.switches.firstMatch.tap()
        XCTAssertTrue(app.buttons["No Recipes Match"].waitForExistence(timeout: 5), "Show only combines with the tag")
        favorites.switches.firstMatch.tap()
        app.buttons["Show 2 Recipes"].firstMatch.tap()

        XCTAssertTrue(app.staticTexts["2 recipes"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Oatmeal Cookies"].exists)
        XCTAssertTrue(gone(app.staticTexts["Apple Pie"]), "the page follows the filters")
        app.staticTexts["Chocolate Chip Cookies"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["2 cups flour"].waitForExistence(timeout: 5), "tapping a recipe opens it")
        shot(app, "4-recipe")
    }

    private func openAllRecipes() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES"]
        app.launch()
        if UIDevice.current.userInterfaceIdiom == .pad {
            let viewAll = app.buttons["View All Recipes"]
            XCTAssertTrue(app.staticTexts["Kitchen"].waitForExistence(timeout: 15))
            for _ in 0..<8 where !viewAll.exists || !viewAll.isHittable { app.swipeUp() }
            viewAll.tap()
        } else {
            XCTAssertTrue(tile(app, "All Recipes").waitForExistence(timeout: 15))
            tile(app, "All Recipes").tap()
        }
        XCTAssertTrue(app.buttons["browse.meal"].waitForExistence(timeout: 10), "All Recipes opens on the sentence")
        return app
    }

    private func tags(of title: String) throws -> [String] {
        try XCTUnwrap(Library(root: library).recipes.list().first { $0.title == title }).tags
    }

    func testTheSentenceNarrowsRecipes() {
        let app = openAllRecipes()
        XCTAssertTrue(tile(app, "Dessert, 3 recipes").exists)
        XCTAssertFalse(tile(app, "Vegetarian, 1 recipe").exists, "a fact isn't a shelf")
        shot(app, "6-browse")
        app.buttons["browse.meal"].tap()
        tile(app, "Dinner").tap()
        XCTAssertTrue(app.staticTexts["1 recipe"].waitForExistence(timeout: 5))
        XCTAssertTrue(gone(tile(app, "Dessert, 3 recipes")), "shelves step aside for the results")
        shot(app, "7-dinner")
        app.buttons["Start Over"].tap()
        XCTAssertTrue(tile(app, "Dessert, 3 recipes").waitForExistence(timeout: 5))
    }

    func testFilingSavesOnDoneAndAsksBeforeDiscarding() throws {
        let app = openAllRecipes()
        tile(app, "Dessert, 3 recipes").tap()
        XCTAssertTrue(app.staticTexts["Apple Pie"].waitForExistence(timeout: 5))
        app.buttons["Cookies"].tap()
        XCTAssertTrue(gone(app.staticTexts["Apple Pie"]), "a section leaves out the rest of its shelf")
        shot(app, "8-shelf")
        app.staticTexts["Oatmeal Cookies"].firstMatch.tap()

        XCTAssertTrue(app.buttons["File Recipe"].waitForExistence(timeout: 10))
        app.buttons["File Recipe"].tap()
        XCTAssertTrue(app.buttons["Dinner"].waitForExistence(timeout: 5))
        app.buttons["Dinner"].firstMatch.tap()
        shot(app, "9-filing")
        XCTAssertEqual(try tags(of: "Oatmeal Cookies"), ["Dessert/Cookies"], "nothing is saved before Done")
        app.buttons["Done"].firstMatch.tap()
        let deadline = Date().addingTimeInterval(10)
        while try tags(of: "Oatmeal Cookies") != ["Dessert/Cookies", "Dinner"], Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(try tags(of: "Oatmeal Cookies"), ["Dessert/Cookies", "Dinner"])

        XCTAssertTrue(app.buttons["File Recipe"].waitForExistence(timeout: 5))
        app.buttons["File Recipe"].tap()
        XCTAssertTrue(app.buttons["New Shelf"].waitForExistence(timeout: 5))
        app.buttons.matching(NSPredicate(format: "label == 'Dinner' AND isSelected == true")).firstMatch.tap()
        let bar = app.navigationBars["File Recipe"].coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        bar.press(forDuration: 0.05, thenDragTo: bar.withOffset(CGVector(dx: 0, dy: 500)))
        let discard = app.buttons["Discard Changes"]
        XCTAssertTrue(discard.waitForExistence(timeout: 5), "swiping down with changes asks first")
        shot(app, "10-discard")
        discard.tap()
        XCTAssertTrue(gone(app.buttons["New Shelf"]))
        XCTAssertEqual(try tags(of: "Oatmeal Cookies"), ["Dessert/Cookies", "Dinner"])
    }

    private func rename(_ app: XCUIApplication, _ old: String, to new: String) {
        app.buttons["More"].firstMatch.tap()
        tile(app, "Rename \(old)").tap()
        let field = app.alerts.textFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count) + new)
        // The alert moves up as the keyboard arrives, out from under a tap.
        let button = app.alerts.buttons["Rename"]
        for _ in 0..<5 where app.alerts.textFields.firstMatch.exists {
            button.tap()
            if field.waitForNonExistence(timeout: 2) { break }
        }
    }

    private func waitForTags(_ expected: [String], of title: String) throws {
        let deadline = Date().addingTimeInterval(10)
        while try tags(of: title) != expected, Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(try tags(of: title), expected, title)
    }

    func testRenamingAShelfAsksBeforeCombiningAndCanBeUndone() throws {
        let app = openAllRecipes()
        tile(app, "Dessert, 3 recipes").tap()
        XCTAssertTrue(app.staticTexts["Apple Pie"].waitForExistence(timeout: 5))
        rename(app, "Dessert", to: "Pasta")
        try waitForTags(["Pasta/Cookies"], of: "Oatmeal Cookies")
        try waitForTags(["Pasta"], of: "Apple Pie")
        XCTAssertTrue(app.staticTexts["Pasta"].waitForExistence(timeout: 5), "the page follows the new name")
        shot(app, "11-renamed")

        rename(app, "Pasta", to: "dinner")
        let combine = app.alerts.buttons["Combine"]
        XCTAssertTrue(combine.waitForExistence(timeout: 5), "a name in use asks first")
        shot(app, "12-combine")
        XCTAssertEqual(try tags(of: "Apple Pie"), ["Pasta"])
        combine.tap()
        try waitForTags(["Dinner"], of: "Apple Pie")
        try waitForTags(["Dinner/Cookies"], of: "Oatmeal Cookies")
        XCTAssertTrue(app.staticTexts["4 recipes"].waitForExistence(timeout: 5))
        shot(app, "13-combined")

        app.buttons["Undo"].firstMatch.tap()
        try waitForTags(["Pasta"], of: "Apple Pie")
        try waitForTags(["Pasta/Cookies"], of: "Oatmeal Cookies")
        try waitForTags(["Vegetarian", "Dinner"], of: "Black Bean Chili")
        XCTAssertTrue(app.staticTexts["3 recipes"].waitForExistence(timeout: 5))
    }

    func testRecipeLinkOpensTheRecipe() {
        let app = openAllRecipes()

        XCUIDevice.shared.system.open(URL(string: "recipes://recipe/\(pieID.uuidString.lowercased())")!)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let open = springboard.buttons["Open"]
        if open.waitForExistence(timeout: 5) { open.tap() }
        XCTAssertTrue(app.staticTexts["6 apples"].waitForExistence(timeout: 10), "the link opens the recipe")
        shot(app, "5-deeplink")
    }
}
#endif
