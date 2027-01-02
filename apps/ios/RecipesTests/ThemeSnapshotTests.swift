import RecipeKit
import SwiftUI
import Testing
@testable import Recipes

@Suite("Theme and timeline", .serialized)
@MainActor
struct ThemeSnapshotTests {
    private func with(_ appearance: Appearance, _ body: () -> Void) {
        SampleData.defaults.set(appearance.rawValue, forKey: AppSettings.Key.appearance)
        defer { SampleData.defaults.removeObject(forKey: AppSettings.Key.appearance) }
        body()
    }

    @Test("appearance settings")
    func settings() {
        assertPageSnapshots(of: AppearanceSettingsPage(), macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }

    @Test("dark is pitch black")
    func classicDark() {
        with(.black) { assertPageSnapshots(of: GroceriesView(layout: .combined)) }
    }

    @Test("sepia")
    func sepia() {
        with(.sepia) { assertPageSnapshots(of: GroceriesView(layout: .combined), coverage: .sheet) }
    }

    @Test("dark sepia")
    func darkSepia() {
        with(.darkSepia) { assertPageSnapshots(of: GroceriesView(layout: .combined), coverage: .darkSheet) }
    }

    #if os(iOS)
    @Test("dark: collections and categories on the Recipes home match")
    func darkRecipesHome() {
        with(.gray) { assertPageSnapshots(of: RootView(tab: .recipes), inNavigationStack: false) }
    }
    #endif

    @Test("a recipe's timeline")
    func timeline() {
        assertPageSnapshots(of: RecipeTimelineSheet(recipeID: SampleData.chili.id), inNavigationStack: false, macSize: SnapshotEnvironment.macSheetSize, coverage: .sheet)
    }
}
