import RecipeKit
import SwiftUI

/// Fills in videos that were saved before their recipe could be read.
@MainActor
enum VideoRecipeFinder {
    private static let waitingKey = "videosAwaitingRecipe"
    private static let tries = 5
    private static let pause: TimeInterval = 6 * 60 * 60

    nonisolated static func isVideo(_ link: URL) -> Bool { YouTubeImporter.videoID(from: link) != nil }

    /// Looks again later, as the app opens, a few times.
    static func keepLooking(for id: Recipe.ID, in defaults: UserDefaults = .standard, now: Date = Date()) {
        var waiting = waiting(in: defaults)
        waiting[id.uuidString] = [now.timeIntervalSinceReferenceDate]
        defaults.set(waiting, forKey: waitingKey)
    }

    static func lookAgain(in library: RecipeLibrary, defaults: UserDefaults = .standard, now: Date = Date()) async {
        guard library.isLoaded else { return }
        for (key, looked) in waiting(in: defaults) {
            guard let id = UUID(uuidString: key), let idea = library.recipe(id: id), idea.isIdea, looked.count <= tries else {
                setLooks(nil, for: key, in: defaults)
                continue
            }
            guard now.timeIntervalSinceReferenceDate - (looked.last ?? 0) > pause else { continue }
            setLooks(looked + [now.timeIntervalSinceReferenceDate], for: key, in: defaults)
            if await findRecipe(for: idea, in: library, quietly: true) { setLooks(nil, for: key, in: defaults) }
        }
    }

    private static func waiting(in defaults: UserDefaults) -> [String: [Double]] { defaults.dictionary(forKey: waitingKey) as? [String: [Double]] ?? [:] }

    private static func setLooks(_ looks: [Double]?, for key: String, in defaults: UserDefaults) {
        var waiting = waiting(in: defaults)
        waiting[key] = looks
        defaults.set(waiting, forKey: waitingKey)
    }

    /// Writes the video's recipe into the idea, keeping its ID, favorite and tags. Returns whether one was found.
    @discardableResult
    static func findRecipe(for idea: Recipe, in library: RecipeLibrary, quietly: Bool = false, progress: ImportProgress? = nil) async -> Bool {
        guard let address = idea.sourceURL, let url = URL(string: address),
              let result = try? await RecipeImporter.importResult(from: url, progress: progress),
              !result.recipe.ingredients.isEmpty || !result.recipe.steps.isEmpty,
              let current = library.recipe(id: idea.id), current.isIdea else {
            if !quietly { ToastCenter.shared.show("Couldn't find a recipe in that video yet", symbol: "exclamationmark.circle.fill") }
            return false
        }
        var recipe = result.recipe
        recipe.id = current.id
        recipe.createdAt = current.createdAt
        recipe.sourceURL = current.sourceURL
        recipe.sourceName = current.sourceName ?? recipe.sourceName
        recipe.isFavorite = current.isFavorite
        recipe.rating = current.rating
        recipe.wantToCook = current.wantToCook
        recipe.queuedAt = current.queuedAt
        recipe.tags = Array(Set(current.tags + recipe.tags)).sorted()
        await library.save(recipe, image: result.imageData.map(ImageChange.set) ?? .unchanged)
        ToastCenter.shared.show("Found the recipe for “\(recipe.title)”", symbol: "sparkles") { await library.save(current) }
        return true
    }
}

extension Feed {
    var isYouTube: Bool { url.contains("youtube.com/feeds/") }
    var symbol: String {
        if isYouTube { return "play.rectangle" }
        if url.contains("reddit.com") { return "bubble.left.and.bubble.right" }
        return "dot.radiowaves.up.forward"
    }
}
