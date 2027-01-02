import RecipeKit
import SwiftUI
import UserNotifications

extension AIAction {
    /// The prompts Your Data lets anyone edit. One somebody already rewrote stays in Older Settings.
    static let offered: [AIAction] = []
}

/// A setting that's no longer offered. It keeps working, and shows here while it differs from its default.
enum OlderSetting: Hashable, Identifiable {
    case defaultMeal, weekStart, recipeDetails, sorting, deleteSwipe, keepAwake, addRecipe
    case feedReader, feedMarkViewed, feedsOffline, search(SearchSetting)
    case backgroundCheck, cleanup(CleanupKind), prompt(AIAction)

    static let all: [OlderSetting] = [.defaultMeal, .weekStart, .addRecipe, .recipeDetails, .sorting, .deleteSwipe, .keepAwake, .feedReader, .feedMarkViewed, .feedsOffline]
        + SearchSetting.allCases.filter { $0.parent != nil }.map(search)
        + [.backgroundCheck] + CleanupKind.allCases.map(cleanup)
        + AIAction.allCases.filter { !AIAction.offered.contains($0) }.map(prompt)

    var id: Self { self }

    /// Compares values, since some keys exist with their default.
    func isChanged(in defaults: UserDefaults) -> Bool {
        func text(_ key: String, _ usual: String) -> Bool { defaults.string(forKey: key).map { $0 != usual } ?? false }
        func flag(_ key: String, _ usual: Bool) -> Bool { defaults.object(forKey: key) != nil && defaults.bool(forKey: key) != usual }
        return switch self {
        case .defaultMeal: text(AppSettings.Key.defaultMeal, MealChoice.automatic.rawValue)
        case .weekStart: text(AppSettings.Key.weekStart, AppSettings.WeekStart.system.rawValue)
        case .recipeDetails:
            defaults.string(forKey: AppSettings.Key.recipeDetails).map { RecipeDetail.parse($0) != Set(RecipeDetail.defaults) } ?? false
        case .sorting: flag(AppSettings.Key.remembersSort, true)
        case .deleteSwipe: flag(AppSettings.Key.showDeleteSwipe, false)
        case .keepAwake: flag(AppSettings.Key.keepAwake, true)
        case .addRecipe: flag(AppSettings.Key.reminderOn(.addRecipe), false)
        case .feedReader: flag(AppSettings.Key.feedReader, true)
        case .feedMarkViewed: text(AppSettings.Key.feedMarkViewed, FeedMarkMode.onClose.rawValue)
        case .feedsOffline: flag(AppSettings.Key.feedsOffline, true)
        case .search(let setting): flag(setting.key, true)
        case .backgroundCheck: flag(AppSettings.Key.scanForCleanups, true)
        case .cleanup(let kind): flag(kind.key, true)
        case .prompt(let action): action.isRewritten(in: defaults)
        }
    }

    static func changed(in defaults: UserDefaults) -> [OlderSetting] { all.filter { $0.isChanged(in: defaults) } }

    fileprivate var group: Group {
        switch self {
        case .defaultMeal, .weekStart, .addRecipe: .plan
        case .recipeDetails, .sorting, .deleteSwipe, .keepAwake: .recipes
        case .feedReader, .feedMarkViewed, .feedsOffline, .search: .discover
        case .backgroundCheck, .cleanup: .improvements
        case .prompt: .prompts
        }
    }

    fileprivate enum Group: String, CaseIterable {
        case plan = "Plan", recipes = "Recipes", discover = "Discover", improvements = "Improvements", prompts = "Prompts"
    }
}

private extension AIAction {
    /// True while there's text of someone's own, even if it's switched off.
    func isRewritten(in defaults: UserDefaults) -> Bool {
        let text = defaults.string(forKey: textKey)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return !text.isEmpty && text != defaultInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// The retired settings someone changed, each with the control it had.
struct OlderSettingsPage: View {
    /// Fixed while the page is open, so a row doesn't vanish under the finger that set it back.
    @State private var settings: [OlderSetting]

    init(settings: [OlderSetting]) { _settings = State(initialValue: settings) }

    var body: some View {
        ThemedForm {
            ForEach(OlderSetting.Group.allCases, id: \.self) { group in
                let rows = settings.filter { $0.group == group }
                if !rows.isEmpty {
                    Section(group.rawValue) { ForEach(rows) { OlderSettingControl(setting: $0) } }
                }
            }
            Section {} footer: {
                Text("You changed these before they left Settings, and they still work. Set one back to how it came, and it's gone from this page next time.")
            }
        }
        .settingsForm()
        .settingsPage("Older Settings")
    }
}

private struct OlderSettingControl: View {
    let setting: OlderSetting

    var body: some View {
        switch setting {
        case .defaultMeal: DefaultMealPicker()
        case .weekStart: WeekStartPicker()
        case .recipeDetails: NavigationLink("Recipe Details") { RecipeDetailsPage() }
        case .sorting: SortingControls()
        case .deleteSwipe: StoredToggle("Show Delete When Swiping", key: AppSettings.Key.showDeleteSwipe, usual: false)
        case .keepAwake: StoredToggle("Keep the Screen Awake in Cook Mode", key: AppSettings.Key.keepAwake, usual: true)
        case .addRecipe: AddRecipeReminder()
        case .feedReader: StoredToggle("Open Articles in Reader", key: AppSettings.Key.feedReader, usual: true)
        case .feedMarkViewed: FeedMarkPicker()
        case .feedsOffline: OfflinePostsToggle()
        case .search(let setting): SearchSettingToggle(setting: setting)
        case .backgroundCheck: StoredToggle("Check in the Background", key: AppSettings.Key.scanForCleanups, usual: true)
        case .cleanup(let kind): StoredToggle(kind.title, key: kind.key, usual: true)
        case .prompt(let action): PromptLink(action: action)
        }
    }
}

private struct StoredToggle: View {
    @AppStorage private var isOn: Bool
    private let title: String

    init(_ title: String, key: String, usual: Bool) {
        self.title = title
        _isOn = AppStorage(wrappedValue: usual, key)
    }

    var body: some View { Toggle(title, isOn: $isOn) }
}

private struct OfflinePostsToggle: View {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @AppStorage(AppSettings.Key.feedsOffline) private var savesOffline = true

    var body: some View {
        Toggle("Save Posts for Offline Reading", isOn: $savesOffline)
            .task(id: savesOffline) {
                if savesOffline { await loader.refreshOffline(library.feeds) }
                #if os(iOS)
                FeedRefresh.schedule()
                #endif
            }
    }
}

private struct DefaultMealPicker: View {
    @AppStorage(AppSettings.Key.defaultMeal) private var meal = MealChoice.automatic.rawValue

    var body: some View {
        Picker("Add Recipes As", selection: $meal) {
            ForEach(MealChoice.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
        }
        .settingsPicker()
    }
}

private struct WeekStartPicker: View {
    @AppStorage(AppSettings.Key.weekStart) private var start = AppSettings.WeekStart.system.rawValue

    var body: some View {
        Picker("Week Starts On", selection: $start) {
            ForEach(AppSettings.WeekStart.allCases, id: \.rawValue) { Text($0.title).tag($0.rawValue) }
        }
        .settingsPicker()
    }
}

private struct FeedMarkPicker: View {
    @AppStorage(AppSettings.Key.feedMarkViewed) private var mode = FeedMarkMode.onClose

    var body: some View {
        Picker("Mark Posts as Viewed", selection: $mode) {
            ForEach(FeedMarkMode.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .settingsPicker()
    }
}

private struct SortingControls: View {
    @AppStorage(AppSettings.Key.remembersSort) private var remembersSort = true
    @AppStorage(AppSettings.Key.defaultSort) private var defaultSort = RecipeSort.recent

    var body: some View {
        Toggle("Remember Last Sort", isOn: $remembersSort)
        if !remembersSort {
            Picker("Default Sort", selection: $defaultSort) {
                ForEach(RecipeSort.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .settingsPicker()
        }
    }
}

private struct AddRecipeReminder: View {
    @State private var authorization = UNAuthorizationStatus.notDetermined

    var body: some View {
        ReminderRow(kind: .addRecipe, title: "Add a Recipe", detail: "A weekly reminder to save something new", authorization: $authorization)
    }
}

private struct RecipeDetailsPage: View {
    @AppStorage(AppSettings.Key.recipeDetails) private var raw = RecipeDetail.raw(RecipeDetail.defaults)

    var body: some View {
        ThemedForm {
            Section {
                ForEach(RecipeDetail.allCases, id: \.self) { detail in
                    Toggle(isOn: Binding(
                        get: { RecipeDetail.parse(raw).contains(detail) },
                        set: { on in
                            var details = RecipeDetail.parse(raw)
                            if on { details.insert(detail) } else { details.remove(detail) }
                            raw = RecipeDetail.raw(details)
                        }
                    )) {
                        Label(detail.title, systemImage: detail.symbol).labelStyle(.settings)
                    }
                }
            } footer: {
                Text("What shows under each recipe's title in cards and lists.")
            }
            Section {
                Button("Use the Standard Ones") { raw = RecipeDetail.raw(RecipeDetail.defaults) }
                    .disabled(RecipeDetail.parse(raw) == Set(RecipeDetail.defaults))
            }
        }
        .settingsForm()
        .settingsPage("Recipe Details")
    }
}

struct PromptLink: View {
    let action: AIAction
    @AppStorage private var customized: Bool

    init(action: AIAction) {
        self.action = action
        _customized = AppStorage(wrappedValue: false, action.isCustomizedKey)
    }

    var body: some View {
        NavigationLink { PromptSettingsPage(action: action) } label: {
            LabeledContent(action.title) { Text(customized ? "On" : "Off") }
        }
    }
}
