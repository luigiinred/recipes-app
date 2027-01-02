#if os(iOS)
import RecipeKit
import XCTest

final class ShelfGroupsUITests: XCTestCase {
    private var library: Library!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        library = Library(root: FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)"))
        for (tag, count) in [("Breads", 4), ("Soups", 3), ("", 3)] {
            for index in 0..<count { _ = try library.recipes.save(Recipe(title: "\(tag.isEmpty ? "Plain" : tag) Dish \(index)", tags: ["Picnic"] + (tag.isEmpty ? [] : [tag]))) }
        }
        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library.root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES"]
        open()
    }

    override func tearDown() { try? FileManager.default.removeItem(at: library.root) }

    private func open() {
        app.launch()
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 20))
        // An iPad has the shelves in the Kitchen itself.
        if app.windows.firstMatch.frame.width < 700 {
            let all = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'All Recipes'")).firstMatch
            XCTAssertTrue(all.waitForExistence(timeout: 20))
            all.tap()
        }
        let shelf = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Picnic'")).firstMatch
        XCTAssertTrue(shelf.waitForExistence(timeout: 20))
        for _ in 0..<4 where !shelf.isHittable { app.swipeUp() }
        shelf.tap()
        XCTAssertTrue(app.buttons["Newest"].waitForExistence(timeout: 10))
        app.buttons["Newest"].tap()
        if app.buttons["Show as List"].exists { app.buttons["Show as List"].tap() }
    }

    private func heading(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "\(name), ")).firstMatch
    }

    private func keep(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    private func toggle(_ name: String) -> XCUIElement { app.switches.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch }

    private func flip(_ name: String) { toggle(name).switches.firstMatch.tap() }

    /// Back on a phone, Done where it's a sheet.
    private func leave() {
        let bar = app.navigationBars["Groups in Picnic"]
        (bar.buttons["Done"].exists ? bar.buttons["Done"] : bar.buttons.firstMatch).tap()
    }

    private func saved() throws -> [String]? { try library.shelfGroups.load().chosen(for: "Picnic") }

    private func waitForSaved(_ expected: [String]?) throws {
        let deadline = Date().addingTimeInterval(8)
        while try saved() != expected, Date() < deadline { Thread.sleep(forTimeInterval: 0.3) }
        XCTAssertEqual(try saved(), expected)
    }

    func testEditingGroupsReordersRemovesAddsAndGoesBackToAutomatic() throws {
        XCTAssertTrue(heading("Breads").waitForExistence(timeout: 5))
        XCTAssertLessThan(heading("Breads").frame.minY, heading("Soups").frame.minY)
        XCTAssertFalse(FileManager.default.fileExists(atPath: library.shelfGroups.url.path), "looking saves nothing")
        keep("grouped")
        app.buttons["Edit Groups"].tap()
        XCTAssertTrue(app.navigationBars["Groups in Picnic"].waitForExistence(timeout: 5))
        keep("edit")

        let handles = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Reorder'"))
        XCTAssertEqual(handles.count, 2)
        handles.element(boundBy: 1).press(forDuration: 0.6, thenDragTo: handles.element(boundBy: 0), withVelocity: .slow, thenHoldForDuration: 0.4)
        try waitForSaved(["Soups", "Breads"])
        XCTAssertEqual(toggle("Automatic").value as? String, "0", "moving one makes the groups your own")
        keep("reordered")
        leave()
        XCTAssertTrue(heading("Soups").waitForExistence(timeout: 5))
        XCTAssertLessThan(heading("Soups").frame.minY, heading("Breads").frame.minY)

        app.terminate()
        open()
        XCTAssertTrue(heading("Soups").waitForExistence(timeout: 5))
        XCTAssertLessThan(heading("Soups").frame.minY, heading("Breads").frame.minY)
        app.buttons["Edit Groups"].tap()
        app.images["minus.circle.fill"].firstMatch.tap()
        let delete = app.buttons["Delete"].firstMatch
        if delete.waitForExistence(timeout: 3) { delete.tap() }
        try waitForSaved(["Breads"])
        app.buttons["Add Soups, 3 recipes"].tap()
        try waitForSaved(["Breads", "Soups"])
        flip("Automatic")
        try waitForSaved(nil)
        flip("Automatic")
        try waitForSaved(["Breads", "Soups"])
        XCTAssertEqual(try library.shelfGroups.load().shelves.count, 1)
    }

    func testShowGroupsOffIsOneListAndOnBringsTheGroupsBack() throws {
        XCTAssertTrue(heading("Breads").waitForExistence(timeout: 5))
        app.buttons["Edit Groups"].tap()
        XCTAssertTrue(app.navigationBars["Groups in Picnic"].waitForExistence(timeout: 5))
        flip("Show Groups")
        try waitForSaved([])
        XCTAssertFalse(app.buttons["Add Soups, 3 recipes"].exists)
        keep("one list")
        leave()
        XCTAssertTrue(app.buttons["Newest"].waitForExistence(timeout: 5))
        XCTAssertFalse(heading("Breads").exists)
        app.buttons["More"].firstMatch.tap()
        app.buttons["Edit Groups"].tap()
        XCTAssertTrue(app.navigationBars["Groups in Picnic"].waitForExistence(timeout: 5))
        flip("Show Groups")
        try waitForSaved(nil)
        leave()
        XCTAssertTrue(heading("Breads").waitForExistence(timeout: 5))
    }
}
#endif
