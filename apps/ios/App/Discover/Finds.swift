import RecipeKit
import SwiftUI

/// Saves, queues and plans found recipes from any view, and says what happened with an Undo.
@MainActor
struct Finds: DynamicProperty {
    @EnvironmentObject private var library: RecipeLibrary
    @EnvironmentObject private var loader: FeedLoader
    @EnvironmentObject private var discover: DiscoverController
    @Environment(\.openURL) private var openURL

    func state(of found: FoundRecipe) -> FoundRecipes.State { library.found.state(of: found) }
    func recipe(for found: FoundRecipe) -> Recipe? { library.found.recipe(for: found) }

    func read(_ found: FoundRecipe) -> FoundRecipes.Reader {
        { [loader, discover] in
            if case .cookbook(let source, let id) = found.origin {
                guard let catalog = discover.catalog(for: source) else { throw MealieError.notMealie }
                return try await catalog.copy(of: id)
            }
            guard let entry = found.entry else { throw FoundRecipes.Failure.unreadable }
            return try await loader.recipe(for: entry)
        }
    }

    func save(_ found: FoundRecipe, read reader: FoundRecipes.Reader? = nil) {
        Task {
            do {
                let change = try await library.found.save(found, read: reader ?? read(found))
                guard let added = change.added else { return }
                tell(added.isIdea ? "Saved. We'll look for the recipe in the video." : "Saved to My Recipes", undo: change)
            } catch {
                explain(FoundRecipes.failure(error), found)
            }
        }
    }

    func queue(_ found: FoundRecipe, at index: Int? = nil) {
        Task {
            let change = await library.found.queue(found, at: index, read: read(found)) { explain($0, found, keptIn: "Up Next") }
            tell(change.isEmpty ? "Already in Up Next" : "Added to Up Next", undo: change)
        }
    }

    func plan(_ found: FoundRecipe, on day: Date, meal: Meal, before target: MealPlanEntry? = nil) async {
        let change = await library.found.plan(found, on: day, meal: meal, before: target, read: read(found)) { explain($0, found, keptIn: "your plan") }
        tell("Planned for \(day.formatted(.dateTime.weekday(.wide)))", undo: change)
    }

    private func tell(_ message: String, undo change: FoundRecipes.Change) {
        guard !change.isEmpty else { return ToastCenter.shared.show(message) }
        ToastCenter.shared.show(message) { [library] in
            if await !library.found.undo(change) { ToastCenter.shared.show("You changed this recipe, so it stays in My Recipes.") }
        }
    }

    private func explain(_ failure: FoundRecipes.Failure, _ found: FoundRecipe, keptIn place: String? = nil) {
        if failure != .cancelled {
            Haptic.problem.play()
            RatingStore.shared.had(.failedImport)
        }
        let symbol = failure == .offline ? "wifi.slash" : "exclamationmark.circle.fill"
        let kept = place.map { " Its name is still in \($0)." } ?? ""
        switch failure {
        case .cancelled: break
        case .offline: ToastCenter.shared.show("You're offline." + (place == nil ? " Save it when you're back." : kept), symbol: symbol)
        case .unreadable:
            guard let address = found.address else { return ToastCenter.shared.show("Couldn't read this recipe." + kept, symbol: symbol) }
            ToastCenter.shared.show("Couldn't read this recipe." + kept, symbol: symbol, offering: "Open Site") { [openURL] in openURL(address) }
        }
    }
}
