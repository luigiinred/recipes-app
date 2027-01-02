import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Settings", .serialized)
@MainActor
struct SettingsSnapshotTests {
    private typealias Key = AppSettings.Key

    private func with(_ values: [String: Any], _ body: () -> Void) {
        for (key, value) in values { SampleData.defaults.set(value, forKey: key) }
        defer { values.keys.forEach { SampleData.defaults.removeObject(forKey: $0) } }
        body()
    }

    private let settingsView = SettingsView(
        listing: URL(string: "https://apps.apple.com/app/id1")!, writeReview: URL(string: "https://apps.apple.com/app/id1?action=write-review")!
    )

    @Test("settings")
    func settings() {
        assertPageSnapshots(of: settingsView, inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .adaptive)
    }

    @Test("retired settings still in use have a row")
    func settingsFromBefore() {
        with([Key.keepAwake: false, Key.weekStart: "monday"]) {
            assertPageSnapshots(of: settingsView, inNavigationStack: false, coverage: .sheet)
        }
    }

    #if os(iOS)
    @Test("sidebar")
    func sidebar() {
        assertPageSnapshots(of: SidebarPage(), coverage: .sheet)
    }

    @Test("quick filters")
    func quickFilters() {
        assertPageSnapshots(of: QuickFiltersSheet(), inNavigationStack: false, coverage: .sheet)
    }
    #endif

    @Test("meals")
    func meals() {
        with([Key.hiddenMeals: "snack", Key.reminderOn(.planWeek): true]) {
            assertPageSnapshots(of: MealsPage(), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
        }
    }

    @Test("your data")
    func data() {
        assertPageSnapshots(of: YourDataPage(intelligence: .notEnabled, savedBytes: 38_000_000), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("your data with no recipes")
    func emptyData() {
        assertPageSnapshots(of: YourDataPage(intelligence: .available, savedBytes: 0).environmentObject(RecipeLibrary(recipes: [])), coverage: .sheet)
    }

    @Test("delete all: the button waits for the word")
    func deleteAll() {
        assertPageSnapshots(of: DeleteAllPage(), named: "waiting", macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
        assertPageSnapshots(of: DeleteAllPage(typed: "delete"), named: "typed", macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("about")
    func about() {
        assertPageSnapshots(of: AboutPage(
            listing: URL(string: "https://apps.apple.com/app/id1")!, version: "1.0 (1)", showsDeveloperTools: false
        ), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("older settings")
    func olderSettings() {
        with([Key.keepAwake: false, Key.weekStart: "monday", Key.feedReader: false, CleanupKind.title.key: false, AIAction.planWeek.isCustomizedKey: true]) {
            assertPageSnapshots(of: OlderSettingsPage(settings: [.weekStart, .keepAwake, .feedReader, .cleanup(.title), .prompt(.planWeek)]), coverage: .sheet)
        }
    }

    @Test("groceries count as syncing with Reminders only once access is granted")
    func reminders() {
        #expect([RemindersStatus.unavailable, .off, .needsAccess, .denied].allSatisfy { !$0.hasAccess })
        #expect([RemindersStatus.syncing, .synced(Date()), .failed("")].allSatisfy { $0.hasAccess })
    }

    @Test("add a meal: Up Next and search")
    func addMealSheet() {
        assertPageSnapshots(of: AddToPlanSheet(destination: .day(SampleData.now), meal: .lunch), inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }
}
