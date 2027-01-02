import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Mealie settings", .serialized)
@MainActor
struct MealieSettingsSnapshotTests {
    private static var report: MealieSync.Report {
        var report = MealieSync.Report()
        report.serverRecipes = 142
        report.recipes.received = 3
        report.recipes.sent = 1
        report.photos.received = 2
        return report
    }

    @Test("not connected")
    func disconnected() {
        assertPageSnapshots(
            of: SyncPage().environmentObject(MealieSyncController(previewing: .disconnected)),
            macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet
        )
    }

    @Test("connected")
    func connected() {
        let mealie = MealieSyncController(previewing: .synced(Date().addingTimeInterval(-3600), problems: []), address: "https://mealie.example.com", username: "sam", report: Self.report, lastSynced: Date().addingTimeInterval(-3600))
        assertPageSnapshots(of: MealieServerPage().environmentObject(mealie), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("syncing")
    func syncing() {
        let mealie = MealieSyncController(previewing: .syncing, address: "https://mealie.example.com", username: "sam", report: Self.report, lastSynced: Date().addingTimeInterval(-3600))
        assertPageSnapshots(of: MealieServerPage().environmentObject(mealie), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("servers")
    func servers() {
        let mealie = MealieSyncController(previewing: .synced(Date().addingTimeInterval(-3600), problems: []), address: "https://mealie.example.com", username: "sam", lastSynced: Date().addingTimeInterval(-3600))
        assertPageSnapshots(of: SyncPage().environmentObject(mealie), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("add server")
    func addServer() {
        assertPageSnapshots(
            of: AddMealieServerSheet().environmentObject(MealieSyncController(previewing: .disconnected)),
            inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet
        )
    }

    @Test("sync stopped before deleting most recipes")
    func blocked() {
        let mealie = MealieSyncController(
            previewing: .failed("This would delete 40 items, which looks like a mistake. Nothing was changed.", canForce: true),
            address: "http://192.168.1.20:9925", username: "sam", refusedDeletions: 40, lastSynced: Date().addingTimeInterval(-7200)
        )
        assertPageSnapshots(of: MealieServerPage().environmentObject(mealie), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
        assertPageSnapshots(of: SyncPage().environmentObject(mealie), named: "sync", macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("offline says when it last synced")
    func offline() {
        let mealie = MealieSyncController(previewing: .failed("Couldn't reach Mealie.", canForce: false), address: "https://mealie.example.com",
                                          lastSynced: Date().addingTimeInterval(-7200), isOffline: true)
        #expect(mealie.syncSummary == "Offline. Last synced 2 hours ago")
        #expect(MealieSyncController(previewing: .idle).syncSummary == "Not synced yet")
    }

    @Test("the last sync reads as one line")
    func changes() {
        #expect(Self.report.changes == "3 recipes received, 1 sent.")
        #expect(MealieSync.Report().changes == "Nothing to change last time.")
    }
}
