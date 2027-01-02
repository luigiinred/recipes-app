import RecipeKit
import SwiftUI

@main
struct RecipesApp: App {
    @StateObject private var library = RecipeLibrary()
    @StateObject private var feeds = FeedLoader()
    @StateObject private var cook = CookSession(restoringFrom: .standard)
    @StateObject private var timers = TimerCenter()
    @StateObject private var router = AppRouter.shared
    @StateObject private var mealie = MealieSyncController()
    @StateObject private var discover = DiscoverController()
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(AppSettings.Key.appearance) private var appearance = Appearance.system

    /// Made before onboarding can finish, which is how it tells someone new from someone updating.
    private let ratings = RatingStore.shared

    init() {
        Appearance.migrateLegacy()
        ReminderCenter.shared.install()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .onboardingTour()
                .readsWindowHeight()
                .mealiePairingPrompt()
                .environmentObject(library)
                .environmentObject(feeds)
                .environmentObject(cook)
                .environmentObject(timers)
                .environmentObject(router)
                .environmentObject(mealie)
                .environmentObject(discover)
                .environment(ratings)
                .appTheme()
                .onChange(of: appearance, initial: true) { Appearance.shared = appearance }
                #if os(macOS)
                .sizedFromEnvironment()
                #endif
                .task { await library.run() }
                #if os(macOS)
                .task { AppIconChoice.current.showInDock() }
                #endif
                .task { await mealie.run() }
                .onChange(of: library.recipes) { mealie.request(); rescheduleReminders() }
                .onChange(of: library.mealPlan) {
                    mealie.request()
                    rescheduleReminders()
                    MealCalendarSync.shared.request(plan: library.mealPlan)
                }
                .onChange(of: library.groceries) { mealie.request() }
                .onChange(of: scenePhase) {
                    switch scenePhase {
                    case .active:
                        mealie.refresh(); mealie.request(); discover.refresh(); rescheduleReminders()
                        MealCalendarSync.shared.request(plan: library.mealPlan)
                        Task { await feeds.refreshOffline(library.feeds); await feeds.publishWidget(library.feeds) }
                        Task { await VideoRecipeFinder.lookAgain(in: library) }
                    #if os(iOS)
                    case .background:
                        FeedRefresh.schedule()
                        Task { await feeds.publishWidget(library.feeds) }
                    #endif
                    default: break
                    }
                }
                .onChange(of: library.isLoaded) { Task { await VideoRecipeFinder.lookAgain(in: library) } }
                .onChange(of: library.feeds) { Task { await feeds.refreshOffline(library.feeds); await feeds.publishWidget(library.feeds) } }
                .onOpenURL(perform: open)
                .task {
                    // App Store captures on an unfolded iPhone Duo can't drive the app with UI tests, so they open a link at launch.
                    if let link = ProcessInfo.processInfo.environment["RECIPES_OPEN_URL"], let url = URL(string: link) { open(url) }
                }
        }
        #if os(iOS)
        .backgroundTask(.appRefresh(FeedRefresh.taskID)) { await FeedRefresh.run() }
        #endif
        #if os(macOS)
        .commands {
            CommandGroup(replacing: .appSettings) {
                Button("Settings…") { router.showsSettings = true }.keyboardShortcut(",", modifiers: .command)
            }
            CommandGroup(after: .sidebar) {
                Button("Edit Kitchen") { router.editsKitchen = true }
            }
            // File → Take Photo with an iPhone or iPad, for a recipe page's photo.
            ImportFromDevicesCommands()
        }
        #endif
    }

    private func open(_ url: URL) {
        if let link = MealieLink(url: url) { router.mealieLink = link }
        else if let id = RecipeLink.cookRecipeID(from: url) { router.cookRecipeID = id }
        else if let id = RecipeLink.recipeID(from: url) { router.recipeID = id }
        else if let destination = RecipeLink.destination(from: url) { router.destination = destination }
        else if let entry = RecipeLink.feedEntry(from: url) {
            let known = (WidgetStore.shared?.loadFeeds().posts.map(\.link) ?? []) + feeds.states.values.flatMap { $0.entries ?? [] }.map(\.link)
            if known.contains(entry.link) { router.feedPost = entry } else { router.unknownPost = entry }
        }
    }

    private func rescheduleReminders() {
        Task { await ReminderCenter.shared.reschedule(plan: library.mealPlan, recipes: library.recipes) }
    }
}
