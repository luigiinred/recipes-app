#if os(iOS)
import XCTest

/// Drives the app through short, paced scenes for the App Store preview video (`app-store/preview/`). Skipped unless APP_PREVIEW_LIB is set.
final class PreviewFootageUITests: XCTestCase {
    private var app: XCUIApplication!
    private let hero = "Burrata in Tomato Sauce"

    private func mark(_ name: String) { print("FOOTAGE \(name) \(Date().timeIntervalSince1970)") }
    private func text(_ label: String) -> XCUIElement { app.staticTexts[label].firstMatch }
    private func pause(_ seconds: Double) { usleep(UInt32(seconds * 1_000_000)) }

    private func start(_ name: String) throws {
        guard let library = ProcessInfo.processInfo.environment["APP_PREVIEW_LIB"] else { throw XCTSkip("Not recording") }
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-defaultMeal", "dinner", "-reviewPromptDismissed", "YES", "-homeCustomizeTipDismissed", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Kitchen"].firstMatch.waitForExistence(timeout: 40))
        pause(2)
        mark("start-\(name)")
    }

    private func scrollTo(_ element: XCUIElement) {
        for _ in 0..<14 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .default); pause(0.4) }
        XCTAssertTrue(element.exists)
    }

    func testHero() throws {
        try start("hero")
        for _ in 0..<4 { app.swipeUp(velocity: .slow); mark("swipe"); pause(0.5) }
        mark("end-hero")
    }

    func testCook() throws {
        try start("cook")
        scrollTo(text(hero)); text(hero).tap(); pause(2); mark("recipe")
        app.buttons["Cook"].firstMatch.tap(); mark("cook"); pause(2.5)
        app.swipeLeft(); mark("step2"); pause(2)
        // The time is part of the step's text, so there is no element to tap.
        app.windows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.27, dy: 0.298)).tap(); mark("timer")
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 2) { allow.tap(); mark("allowed") }
        pause(2.5)
        app.swipeLeft(); mark("step3"); pause(1.5)
        app.swipeLeft(); mark("step4"); pause(3)
        mark("end-cook")
    }

    func testPlan() throws {
        try start("plan")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Plan'")).firstMatch.tap(); pause(2.5); mark("week")
        let add = app.buttons["Add to \(Date().formatted(.dateTime.weekday(.wide)))"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 8))
        add.tap(); mark("picker"); pause(1.5)
        let field = app.searchFields.firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 8))
        field.tap(); pause(1); mark("typing")
        for character in "Taco night" { field.typeText(String(character)); pause(0.1) }
        pause(0.6); field.typeText("\n"); mark("added"); pause(3)
        mark("end-plan")
    }

    func testShop() throws {
        try start("shop")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Groceries'")).firstMatch.tap(); pause(2.5); mark("list")
        for item in ["Tomatoes", "Lemons", "Arugula", "Burrata"] {
            let row = text(item); guard row.exists else { continue }
            app.windows.firstMatch.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: 32, dy: row.frame.midY + 8)).tap()
            mark("check"); pause(0.9)
        }
        pause(2); mark("end-shop")
    }
}
#endif
