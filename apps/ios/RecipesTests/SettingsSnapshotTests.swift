import SwiftUI
import Testing
@testable import Recipes

@Suite("Settings", .serialized)
@MainActor
struct SettingsSnapshotTests {
    @Test("settings")
    func settings() {
        assertPageSnapshots(of: SettingsView(
            intelligenceOverride: (.notEnabled, false),
            listing: URL(string: "https://apps.apple.com/app/id1")!,
            writeReview: URL(string: "https://apps.apple.com/app/id1?action=write-review")!
        ), inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    #if os(iOS)
    @Test("home sections")
    func home() {
        assertPageSnapshots(of: HomeSettingsPage(), coverage: .sheet)
    }

    #if os(iOS)
    @Test("layout lists everything on Home")
    func layout() {
        assertPageSnapshots(of: TabsSettingsPage(), coverage: .sheet)
    }
    #endif
    #endif

    @Test("data")
    func data() {
        assertPageSnapshots(of: DataSettingsPage(), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("features")
    func features() {
        assertPageSnapshots(of: FeaturesSettingsPage(), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("reminders")
    func reminders() {
        assertPageSnapshots(of: RemindersSettingsPage(), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("add a meal: Up Next and search")
    func addMealSheet() {
        assertPageSnapshots(of: AddToPlanSheet(destination: .day(SampleData.now), meal: .lunch), inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }
}
