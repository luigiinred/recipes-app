#if os(iOS)
import RecipeKit
import XCTest

final class ShelfPickUITests: XCTestCase {
    private var library: Library!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        library = Library(root: FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)"))
        for index in 0..<6 { _ = try library.recipes.save(dish("Picnic Dish \(index)", index < 2 ? "Picnic/Salads" : "Picnic")) }
        for index in 0..<3 { _ = try library.recipes.save(dish("Potluck Dish \(index)", "Potluck")) }
        for index in 0..<6 { _ = try library.recipes.save(Recipe(title: "Potluck Idea \(index)", tags: ["Potluck"])) }
        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library.root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES"]
        app.launch()
        // An iPad has the shelves in the Kitchen itself.
        if UIDevice.current.userInterfaceIdiom == .phone {
            let all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'All Recipes'")).firstMatch
            XCTAssertTrue(all.waitForExistence(timeout: 20))
            all.tap()
        }
    }

    private func dish(_ title: String, _ tag: String) -> Recipe { Recipe(title: title, ingredients: ["1 onion"], steps: ["Chop it."], tags: [tag]) }

    override func tearDown() { try? FileManager.default.removeItem(at: library.root) }

    private func openShelf(_ name: String) {
        let shelf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
        XCTAssertTrue(shelf.waitForExistence(timeout: 20))
        for _ in 0..<4 where !shelf.isHittable { app.swipeUp() }
        shelf.tap()
        XCTAssertTrue(app.buttons["Newest"].waitForExistence(timeout: 10))
    }

    /// The dealt title leads the page, ahead of the list's rows.
    private var dealt: String {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Picnic Dish'")).allElementsBoundByIndex.min { $0.frame.minY < $1.frame.minY }!.label.components(separatedBy: ",")[0]
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testDealsEachDishOnceThenOpensAndPlansOne() throws {
        openShelf("Picnic")
        app.buttons["Pick One for Me"].tap()
        XCTAssertTrue(app.staticTexts["How about this?"].waitForExistence(timeout: 5))
        sleep(1)
        keep("dealt")
        var seen = [dealt]
        for _ in 0..<5 {
            app.buttons["Another"].tap()
            sleep(1)
            seen.append(dealt)
        }
        XCTAssertEqual(Set(seen).count, 6, "\(seen)")
        let last = seen[5]
        app.buttons["Another"].tap()
        sleep(1)
        XCTAssertNotEqual(dealt, last)

        let title = dealt
        app.buttons["Plan for Tonight"].tap()
        XCTAssertTrue(app.staticTexts["On for Tonight"].waitForExistence(timeout: 5))
        keep("planned")
        let deadline = Date().addingTimeInterval(8)
        while try library.mealPlan.list().isEmpty, Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(try library.mealPlan.list().map(\.title), [title])

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(title), Added")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["How about this?"].waitForNonExistence(timeout: 5))
        keep("opened")
        app.buttons["BackButton"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["How about this?"].waitForExistence(timeout: 5))
        app.buttons["Close"].tap()
        XCTAssertTrue(app.buttons["Pick One for Me"].waitForExistence(timeout: 5))
    }

    func testChoosesFromTheSectionOnScreen() {
        openShelf("Picnic")
        app.buttons["Salads"].firstMatch.tap()
        app.buttons["Pick One for Me"].tap()
        XCTAssertTrue(app.staticTexts["How about this?"].waitForExistence(timeout: 5))
        var seen: Set<String> = []
        for _ in 0..<4 {
            sleep(1)
            seen.insert(dealt)
            app.buttons["Another"].tap()
        }
        XCTAssertEqual(seen, ["Picnic Dish 0", "Picnic Dish 1"])
    }

    func testIdeasDoNotCountTowardTheButton() {
        openShelf("Potluck")
        XCTAssertFalse(app.buttons["Pick One for Me"].exists)
    }
}
#endif
