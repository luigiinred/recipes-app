import Foundation
import RecipeKit
import Testing
@testable import Recipes

@Suite("Older settings")
@MainActor
struct OlderSettingsTests {
    private let suite = "OlderSettings-\(UUID().uuidString)"

    private func changed(_ values: [String: Any]) -> [OlderSetting] {
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        for (key, value) in values { defaults.set(value, forKey: key) }
        return OlderSetting.changed(in: defaults)
    }

    @Test("a new install has none")
    func fresh() {
        #expect(changed([:]).isEmpty)
    }

    @Test("a default that was written down isn't a change")
    func sameAsDefault() {
        let written: [String: Any] = [
            AppSettings.Key.keepAwake: true, AppSettings.Key.weekStart: "system", AppSettings.Key.defaultMeal: MealChoice.automatic.rawValue,
            AppSettings.Key.recipeDetails: "tags,rating,favorite,upNext", AppSettings.Key.remembersSort: true, AppSettings.Key.feedReader: true,
            AppSettings.Key.showDeleteSwipe: false, AppSettings.Key.defaultSort: RecipeSort.recent.rawValue, SearchSetting.searchWeb.key: true,
            CleanupKind.notes.key: true, AIAction.webPage.isCustomizedKey: true, AIAction.webPage.textKey: AIAction.webPage.defaultInstructions,
            AppSettings.Key.reminderOn(.addRecipe): false,
        ]
        #expect(changed(written).isEmpty)
    }

    @Test("each changed setting is listed on its own")
    func one() {
        let cases: [(String, Any, OlderSetting)] = [
            (AppSettings.Key.keepAwake, false, .keepAwake),
            (AppSettings.Key.weekStart, "monday", .weekStart),
            (AppSettings.Key.defaultMeal, "dinner", .defaultMeal),
            (AppSettings.Key.recipeDetails, "", .recipeDetails),
            (AppSettings.Key.remembersSort, false, .sorting),
            (AppSettings.Key.showDeleteSwipe, true, .deleteSwipe),
            (AppSettings.Key.feedReader, false, .feedReader),
            (AppSettings.Key.feedMarkViewed, "manual", .feedMarkViewed),
            (AppSettings.Key.feedsOffline, false, .feedsOffline),
            (AppSettings.Key.scanForCleanups, false, .backgroundCheck),
            (AppSettings.Key.reminderOn(.addRecipe), true, .addRecipe),
            (SearchSetting.searchYouTube.key, false, .search(.searchYouTube)),
            (CleanupKind.steps.key, false, .cleanup(.steps)),
            (AIAction.planWeek.textKey, "Only soup.", .prompt(.planWeek)),
        ]
        for (key, value, setting) in cases { #expect(changed([key: value]) == [setting], "\(key)") }
    }
}
