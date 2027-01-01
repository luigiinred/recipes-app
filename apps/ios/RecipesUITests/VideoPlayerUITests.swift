#if os(iOS)
import RecipeKit
import XCTest

final class VideoPlayerUITests: XCTestCase {
    private var library: Library!

    override func setUpWithError() throws {
        continueAfterFailure = false
        library = Library(root: FileManager.default.temporaryDirectory.appendingPathComponent("recipes-ui-\(UUID().uuidString)"))
        let steps = (1...12).map { "Step \($0). Stir the pot slowly and keep the heat at medium so nothing catches on the bottom." }
        try library.recipes.save(Recipe(title: "Pasta Video", ingredients: ["1 lb pasta"], steps: steps, sourceURL: "https://www.youtube.com/watch?v=aqz-KE-bpKQ"))
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        try? FileManager.default.removeItem(at: library.root)
    }

    func testTheSmallPlayerMovesResizesAndReturnsToTheTop() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .phone)
        XCUIDevice.shared.orientation = .portrait
        let app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library.root.path
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-reviewPromptDismissed", "YES",
                                "-videoMiniCorner", "topTrailing", "-videoMiniZoom", "1"]
        app.launch()
        XCTAssertTrue(app.buttons["Settings"].firstMatch.waitForExistence(timeout: 20))
        let card = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Pasta Video'")).firstMatch
        for _ in 0..<6 where !(card.exists && card.isHittable) { app.swipeUp() }
        card.tap()
        let play = app.buttons["Play video"].firstMatch
        XCTAssertTrue(play.waitForExistence(timeout: 5))
        play.tap()

        let top = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.22))
        top.press(forDuration: 0.03, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6)), withVelocity: .fast, thenHoldForDuration: 0)
        let mini = app.descendants(matching: .any)["video.mini"].firstMatch
        XCTAssertTrue(mini.waitForExistence(timeout: 5), "Swiping the video down pops it out")
        XCTAssertLessThan(mini.frame.width, app.frame.width / 2)

        mini.tap()
        XCTAssertTrue(mini.waitForNonExistence(timeout: 5), "Tapping it puts it back at the top")

        XCUIDevice.shared.orientation = .landscapeLeft
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.9))
            .press(forDuration: 0.03, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.7, dy: 0.1)), withVelocity: .fast, thenHoldForDuration: 0)
        XCTAssertTrue(mini.waitForExistence(timeout: 5), "Scrolling a landscape page docks the video in a corner")
    }
}
#endif
