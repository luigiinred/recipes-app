#if os(iOS)
import RecipeKit
import XCTest

final class ShelfUITests: XCTestCase {
    private var root: URL!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        let library = Library(root: root)
        for (index, letter) in "ABCDEFGHIJKLMNOPQRST".enumerated() {
            _ = try library.recipes.save(Recipe(title: "\(letter) Casserole \(index)", tags: ["Soups"], createdAt: Date(timeIntervalSince1970: Double(1_700_000_000 + index * 86_400))))
        }
        for title in ["Corn Chowder", "Lentil Soup", "Chocolate Cake"] { _ = try library.recipes.save(Recipe(title: title, tags: ["Weeknight"])) }
        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES"]
        app.launch()
        if UIDevice.current.userInterfaceIdiom == .phone {
            let all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'All Recipes'")).firstMatch
            XCTAssertTrue(all.waitForExistence(timeout: 20))
            all.tap()
            XCTAssertTrue(app.buttons["browse.meal"].waitForExistence(timeout: 10))
        }
        let shelf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Soups'")).firstMatch
        XCTAssertTrue(shelf.waitForExistence(timeout: 20))
        for _ in 0..<4 where !shelf.isHittable { app.swipeUp() }
        shelf.tap()
        XCTAssertTrue(app.buttons["A–Z"].waitForExistence(timeout: 10))
        if app.buttons["Show as List"].exists { app.buttons["Show as List"].tap() }
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func row(_ letter: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(letter) Casserole")).firstMatch
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    func testDraggingTheLettersJumpsToEach() {
        app.buttons["A–Z"].tap()
        let letters = app.descendants(matching: .any)["Letters"].firstMatch
        XCTAssertTrue(letters.waitForExistence(timeout: 5))
        XCTAssertTrue(row("A").isHittable)
        letters.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
            .press(forDuration: 0.1, thenDragTo: letters.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)), withVelocity: .slow, thenHoldForDuration: 0.5)
        sleep(1)
        keep("dragged")
        XCTAssertFalse(row("A").exists && row("A").isHittable)
        XCTAssertTrue(["L", "M", "N"].contains { row($0).isHittable })
        XCTAssertTrue(app.navigationBars["Soups"].exists)
        let cards = app.buttons["Show as Cards"]
        for _ in 0..<6 where !(cards.exists && cards.isHittable) { app.swipeDown(velocity: .fast) }
        XCTAssertFalse(app.navigationBars["Soups"].exists)
        cards.tap()
        for round in 0..<3 {
            letters.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
                .press(forDuration: 0.1, thenDragTo: letters.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.62)), withVelocity: .slow, thenHoldForDuration: 0.5)
            sleep(1)
            keep("dragged-cards")
            XCTAssertTrue(["L", "M", "N"].contains { row($0).isHittable })
            XCTAssertTrue(app.navigationBars["Soups"].exists, "round \(round)")
            for _ in 0..<6 where !(app.buttons["Show as List"].exists && app.buttons["Show as List"].isHittable) { app.swipeDown(velocity: .fast) }
        }
    }

    func testAddingWhatLooksLikeItBelongs() {
        app.buttons["Newest"].tap()
        let add = app.buttons["Add Corn Chowder to Soups"]
        for _ in 0..<8 where !(add.exists && add.isHittable) { app.swipeUp() }
        keep("offer")
        XCTAssertFalse(app.buttons["Add Chocolate Cake to Soups"].exists)
        add.tap()
        XCTAssertTrue(add.waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Undo"].waitForExistence(timeout: 5))
        app.buttons["Undo"].tap()
        XCTAssertTrue(add.waitForExistence(timeout: 5))
        app.buttons["Don't Suggest Lentil Soup for Soups"].tap()
        XCTAssertTrue(app.buttons["Add Lentil Soup to Soups"].waitForNonExistence(timeout: 5))
    }
}
#endif
