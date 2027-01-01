import Foundation
import RecipeKit

/// Lets an intent ask the running app to show a recipe or start cooking.
@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    @Published var recipeID: UUID?
    @Published var cookRecipeID: UUID?
    @Published var reminder: ReminderKind?
    @Published var mealieLink: MealieLink?
    @Published var destination: AppDestination?
    @Published var feedPost: FeedEntry?
    /// A page some link wants to open, from a site that isn't followed. Nothing is fetched until the person agrees.
    @Published var unknownPost: FeedEntry?
    /// A cookbook for Discover to open with.
    @Published var cookbook: UUID?
    /// Set by the tab bar's add button; the tab it names starts adding and clears it.
    @Published var add: AppDestination?
    /// A recipe to open straight into editing, on a Mac where its page edits in place.
    @Published var editRecipeID: UUID?
    /// The Mac shows Settings as a section of the main window.
    @Published var showsSettings = false
    /// The Mac's Edit Kitchen command; the Kitchen opens its list and clears it.
    @Published var editsKitchen = false

    func open(cookbook id: UUID) {
        cookbook = id
        destination = .feeds
    }
}
