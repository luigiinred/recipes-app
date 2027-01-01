#if os(iOS)
import RecipeKit
import XCTest

final class StepPhotoUITests: XCTestCase {
    private var root: URL!
    private var library: Library!
    private var recipe: Recipe!
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        root = FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)")
        library = Library(root: root)
        recipe = try library.recipes.save(Recipe(title: "Tomato Soup", ingredients: ["4 tomatoes"], steps: ["Chop.", "Simmer for 20 minutes.", "Serve."]))
        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = root.path
        app.launchEnvironment["RECIPES_OPEN_URL"] = "recipes://recipe/\(recipe.id.uuidString.lowercased())"
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES", "-suggestCleanups", "NO"]
        app.launch()
    }

    override func tearDown() {
        app.terminate()
        try? FileManager.default.removeItem(at: root)
    }

    private func photoSteps() throws -> [Int] {
        let stored = try XCTUnwrap(library.recipes.list().first)
        return stored.steps.indices.filter { stored.stepImage(forStep: $0) != nil }
    }

    private func pickAPhoto() {
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo,'")).firstMatch
        XCTAssertTrue(photo.waitForExistence(timeout: 20), app.debugDescription)
        photo.tap()
    }

    private func shot(_ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        (shot.name, shot.lifetime) = (name, .keepAlways)
        add(shot)
    }

    func testAddingFromTheRecipePageThenRemovingAndUndoing() throws {
        let add = app.buttons["recipe.addStepPhoto"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 30))
        for _ in 0..<4 where !add.isHittable || add.frame.maxY > app.frame.height * 0.6 { app.swipeUp(velocity: .slow) }
        add.tap()
        app.buttons["2. Simmer for 20 minutes."].firstMatch.tap()
        XCTAssertTrue(app.buttons["Choose Photo"].firstMatch.waitForExistence(timeout: 5))
        shot("step-menu")
        app.buttons["Choose Photo"].firstMatch.tap()
        pickAPhoto()
        XCTAssertTrue(app.staticTexts["Added a photo to step 2"].firstMatch.waitForExistence(timeout: 10))
        shot("recipe-added")
        XCTAssertEqual(try photoSteps(), [1])

        app.staticTexts["Simmer for 20 minutes."].firstMatch.press(forDuration: 1.2)
        XCTAssertTrue(app.buttons["Remove Photo"].firstMatch.waitForExistence(timeout: 5))
        shot("step-held")
        app.buttons["Remove Photo"].firstMatch.tap()
        let undo = app.buttons["Undo"].firstMatch
        XCTAssertTrue(undo.waitForExistence(timeout: 5))
        XCTAssertEqual(try photoSteps(), [])
        undo.tap()
        let isBack = XCTNSPredicateExpectation(predicate: NSPredicate { [self] _, _ in (try? photoSteps()) == [1] }, object: nil)
        XCTAssertEqual(XCTWaiter().wait(for: [isBack], timeout: 5), .completed)
    }

    func testAddingInCookModeKeepsTheStep() throws {
        XCTAssertTrue(app.buttons["Cook"].firstMatch.waitForExistence(timeout: 30))
        app.buttons["Cook"].firstMatch.tap()
        let progress = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Step' AND value CONTAINS 'of 3'")).firstMatch
        XCTAssertTrue(progress.waitForExistence(timeout: 10))
        app.swipeLeft()
        let camera = app.buttons["Add a photo to step 2"].firstMatch
        XCTAssertTrue(camera.waitForExistence(timeout: 5))
        let close = app.buttons["Close Cook Mode"].firstMatch.frame
        XCTAssertGreaterThanOrEqual(camera.frame.width, close.width - 0.5)
        XCTAssertGreaterThanOrEqual(camera.frame.height, close.height - 0.5)
        camera.tap()
        XCTAssertTrue(app.buttons["Choose Photo"].firstMatch.waitForExistence(timeout: 5))
        shot("cook-menu")
        app.buttons["Choose Photo"].firstMatch.tap()
        pickAPhoto()
        XCTAssertTrue(app.buttons["Change the photo for step 2"].firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(progress.value as? String, "2 of 3")
        shot("cook-added")
        XCTAssertEqual(try photoSteps(), [1])
    }
}
#endif
