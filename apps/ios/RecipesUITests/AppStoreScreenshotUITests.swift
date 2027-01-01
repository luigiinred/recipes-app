#if os(iOS)
import XCTest

/// Drives the app to one screen and saves a screenshot for the App Store (`app-store/`). Skipped unless APP_STORE_SCENE is set.
final class AppStoreScreenshotUITests: XCTestCase {
    private var app: XCUIApplication!
    private let hero = "Brown Butter Chocolate Chip Cookies"

    func testCapture() throws {
        let env = ProcessInfo.processInfo.environment
        guard let named = env["APP_STORE_SCENE"], let out = env["APP_STORE_OUT"], let library = env["APP_STORE_LIB"] else {
            throw XCTSkip("Not capturing App Store screenshots")
        }
        continueAfterFailure = false
        let dark = named.hasSuffix("-dark")
        let scene = named.replacingOccurrences(of: "-dark", with: "")

        app = XCUIApplication()
        app.launchEnvironment["RECIPES_DIR"] = library
        app.launchArguments += ["-syncGroceriesWithReminders", "NO", "-onboardingCompleted", "YES", "-defaultMeal", "lunch", "-reviewPromptDismissed", "YES", "-hiddenTabs", "feeds"]
        if dark { app.launchArguments += ["-AppleInterfaceStyle", "Dark"] }
        if scene == "home" {
            app.launchArguments += ["-homeSections", "feeds,tags,recipes,today,upNext,favorites,discover", "-hiddenHomeSections", "today,upNext,favorites,discover"]
        }
        if scene == "discover" {
            app.launchArguments += ["-homeSections", "discover,today,upNext,favorites,tags,feeds,recipes", "-hiddenHomeSections", ""]
        }
        if let link = env["APP_STORE_OPEN_URL"], !link.isEmpty { app.launchEnvironment["RECIPES_OPEN_URL"] = link }
        if env["APP_STORE_LANDSCAPE"] == "1" { XCUIDevice.shared.orientation = .landscapeLeft }
        app.launch()

        let loaded = NSPredicate(format: "label == 'Brown Butter Chocolate Chip Cookies' OR label == 'Today' OR label == 'Shelves' OR label == '19' OR label == '19 recipes'")
        XCTAssertTrue(app.staticTexts.matching(loaded).firstMatch.waitForExistence(timeout: 40), "library should load")
        sleep(3)
        let regular = app.windows.firstMatch.frame.width > 700
        // Hiding the sidebar would also dismiss the popover asking to open a link.
        if regular, env["APP_STORE_OPEN_URL"]?.isEmpty ?? true { hideSidebar() }

        switch scene {
        case "home":
            break
        case "library":
            if regular, env["APP_STORE_STYLE"] == "list" {
                showAllRecipes()
                openRecipe(hero)
            }
        case "list":
            break
        case "recipe":
            showAllRecipes()
            openRecipe(hero)
        case "ingredients":
            showAllRecipes()
            openRecipe(hero)
            app.swipeUp()
            app.swipeUp()
        case "cook":
            showAllRecipes()
            openRecipe(hero)
            tapButton("Cook")
            sleep(3)
            app.swipeLeft()
            sleep(1)
            app.swipeLeft()
        case "plan":
            openWeek()
        case "upnext":
            tab("Up Next")
            if regular { openRecipe("Slow-Braised Beef") }
        case "groceries":
            tab("Groceries")
        case "settings":
            tab("Settings")
        case "roundtrip":
            tab("Settings")
            tab("Kitchen")
        case "search":
            app.searchFields.firstMatch.tap()
        case "import":
            tapButton("Add Recipe")
            tapButton("Import from Web or YouTube…")
            let field = app.textFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 15))
            // On iPad the sheet is still settling after the first tap, which can leave the field without focus.
            for attempt in 0..<4 where !((field.value(forKey: "hasKeyboardFocus") as? Bool) ?? false) {
                if attempt % 2 == 0 { field.tap() } else { field.press(forDuration: 0.6) }
                sleep(2)
            }
            field.typeText("http://localhost:8765/lemon-herb-gnocchi.html")
            tapButton("Import")
            let previewed = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Lemon Herb Gnocchi' OR value == 'Lemon Herb Gnocchi'")).firstMatch.waitForExistence(timeout: 40)
            try XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: "\(out)/\(named).png"))
            XCTAssertTrue(previewed, "the import should open a preview")
        case "idea":
            openWeek()
            let add = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add meal on'")).allElementsBoundByIndex.first(where: \.isHittable)
            XCTAssertNotNil(add, "No Add meal button")
            add?.tap()
            let field = app.textFields.firstMatch
            XCTAssertTrue(field.waitForExistence(timeout: 8))
            field.tap()
            field.typeText("Taco night")
            tapIdeaAdd()
            XCTAssertTrue(app.staticTexts["Taco night"].firstMatch.waitForExistence(timeout: 8), "the idea should join the week")
        case "cleanup":
            showAllRecipes()
            openRecipe(hero)
            tapButton("More")
            tapButton("Edit")
            let cleanUp = app.buttons["Clean Up with Apple Intelligence"].firstMatch
            for _ in 0..<8 where !cleanUp.exists || !cleanUp.isHittable { app.swipeUp() }
            XCTAssertTrue(cleanUp.exists, "No Clean Up button")
        case "smartplan":
            openWeek()
            tapButton("Smart Plan")
            sleep(8)
        case "discover":
            _ = app.buttons["Add to Discover"].firstMatch.waitForExistence(timeout: 20)
            tapButton("Add to Discover")
            let browse = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Browse Shared Recipes'")).firstMatch
            let entry = app.descendants(matching: .any).matching(NSPredicate(format: "label == 'Shared Recipes' OR label BEGINSWITH 'Browse Shared Recipes'")).firstMatch
            XCTAssertTrue(entry.waitForExistence(timeout: 20), "Discover should appear once the server is added")
            sleep(2)
            if regular, !browse.exists {
                tab("Shared Recipes")
            } else {
                for _ in 0..<12 where !(browse.exists && browse.isHittable) { app.swipeUp(velocity: .default); usleep(400_000) }
                XCTAssertTrue(browse.exists, "No Discover entry")
                browse.tap()
            }
            sleep(3)
            open("All Recipes")
            sleep(6)
        case "mealie":
            _ = app.buttons["Connect"].firstMatch.waitForExistence(timeout: 20)
            tapButton("Connect")
            sleep(6)
            if app.buttons["Settings"].firstMatch.exists { tapButton("Settings") } else { tab("Settings") }
            sleep(1)
            let row = app.buttons["Mealie"].firstMatch
            for _ in 0..<8 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .default); usleep(400_000) }
            row.tap()
            let synced = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Synced'")).firstMatch
            XCTAssertTrue(synced.waitForExistence(timeout: 90), "Mealie should finish a sync")
        default:
            XCTFail("Unknown scene \(scene)")
        }

        sleep(3)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try png.write(to: URL(fileURLWithPath: "\(out)/\(named).png"))
    }

    private func hideSidebar() {
        let hide = app.buttons["Hide Sidebar"].firstMatch
        guard hide.waitForExistence(timeout: 5) else { return }
        hide.tap()
        sleep(2)
    }

    /// Some layouts start on the recipe cards; the others list collections first.
    private func showAllRecipes() {
        let row = app.staticTexts[hero].firstMatch
        for _ in 0..<16 where !(row.exists && row.isHittable) { app.swipeUp(velocity: .default); usleep(400_000) }
        XCTAssertTrue(row.exists, "No \(hero)")
    }

    private func open(_ title: String) {
        let row = app.staticTexts[title].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "No \(title)")
        row.tap()
        sleep(1)
    }

    private func openRecipe(_ title: String) {
        let row = app.staticTexts[title].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10), "No \(title)")
        row.tap()
        sleep(2)
    }

    /// A page is a tile on the iPhone Home, or a row in the iPad sidebar.
    private func tab(_ name: String) {
        if name == "Settings", app.navigationBars["Kitchen"].buttons["More"].exists { app.navigationBars["Kitchen"].buttons["More"].tap() }
        let tile = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ OR label == %@", name + ",", "Open " + name)).firstMatch
        let places: [XCUIElement] = [app.buttons[name].firstMatch, tile, app.cells.staticTexts[name].firstMatch, app.staticTexts[name].firstMatch]
        let deadline = Date().addingTimeInterval(10)
        while Date() < deadline {
            if let target = places.first(where: { $0.exists && $0.isHittable }) {
                target.tap()
                sleep(1)
                return
            }
            usleep(300_000)
        }
        print(app.debugDescription)
        XCTFail("No tab \(name)")
    }

    private func openWeek() {
        tab("Plan")
        if app.buttons["My Week"].firstMatch.waitForExistence(timeout: 2) { tapButton("My Week") }
    }

    /// Submits the meal sheet's idea field; the tab bar and the Plan toolbar have Add buttons of their own.
    private func tapIdeaAdd() {
        app.textFields.firstMatch.typeText("\n")
    }

    private func tapButton(_ name: String) {
        XCTAssertTrue(app.buttons[name].firstMatch.waitForExistence(timeout: 8), "No button \(name)")
        let screen = app.windows.firstMatch.frame
        let candidates = app.buttons.matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex
        // Frames, not isHittable: a hidden copy has no hit point and makes XCTest fail. The visible one is the lowest.
        guard let button = candidates
            .filter({ $0.exists && !$0.frame.isEmpty && screen.contains(CGPoint(x: $0.frame.midX, y: $0.frame.midY)) })
            .max(by: { $0.frame.minY < $1.frame.minY }) else {
            return XCTFail("No visible button \(name)")
        }
        button.tap()
    }
}
#endif
