import Foundation

/// Recognizes copies of the same recipe.
public enum RecipeDuplicates {
    /// The title without the "(2)" style endings Mealie adds to a name that's taken, lowercased.
    public static func baseTitle(_ title: String) -> String {
        var text = normalized(title)
        while let range = text.range(of: #"\s*\(\d+\)$"#, options: .regularExpression) { text.removeSubrange(range) }
        return text
    }

    /// Equal for recipes with the same title, ingredients and steps. Ideas have neither, so their other words count too.
    static func contentKey(_ recipe: Recipe) -> String {
        // Saving standardizes a recipe and syncing one in doesn't, so the same recipe can be on disk either way.
        let recipe = recipe.standardized()
        var fields = [baseTitle(recipe.title), recipe.ingredients.map(normalized).joined(separator: "\n"), recipe.steps.map(normalized).joined(separator: "\n")]
        if recipe.isIdea { fields += [normalized(recipe.summary), normalized(recipe.notes), recipe.sourceURL ?? ""] }
        return fields.joined(separator: "\u{1F}")
    }

    public struct Group: Equatable, Sendable {
        /// The copy to keep, with what only the others had filled in.
        public var kept: Recipe
        public var removed: [Recipe]
        /// A removed copy whose photo the kept one takes, having none.
        public var photoFrom: UUID?
    }

    /// Every set of copies. Mealie's empty "1 Cup Flour" recipes count as copies of the real recipe with their name.
    public static func groups(in recipes: [Recipe], withPhotos photos: Set<UUID>) -> [Group] {
        let (empty, real) = (recipes.filter(isMealieTemplate), recipes.filter { !isMealieTemplate($0) })
        var emptyByTitle = Dictionary(grouping: empty) { baseTitle($0.title) }
        return Dictionary(grouping: real, by: contentKey).values
            .map { $0.sorted { rank($0, photos) < rank($1, photos) } }
            .sorted { rank($0[0], photos) < rank($1[0], photos) }
            .compactMap { copies in
                let others = Array(copies.dropFirst())
                let removed = others + (emptyByTitle.removeValue(forKey: baseTitle(copies[0].title)) ?? [])
                guard !removed.isEmpty else { return nil }
                let photo = photos.contains(copies[0].id) ? nil : others.first { photos.contains($0.id) }?.id
                return Group(kept: others.reduce(copies[0], merging), removed: removed, photoFrom: photo)
            }
    }

    static func isMealieTemplate(_ recipe: Recipe) -> Bool {
        recipe.ingredients.map(normalized) == ["1 cup flour"] && recipe.steps.count == 1
            && normalized(recipe.steps[0]).hasPrefix("recipe steps as well as other fields")
    }

    private static func rank(_ recipe: Recipe, _ photos: Set<UUID>) -> (Int, Int, Date, String) {
        (photos.contains(recipe.id) ? 0 : 1, baseTitle(recipe.title) == normalized(recipe.title) ? 0 : 1, recipe.createdAt, recipe.id.uuidString)
    }

    private static func merging(_ kept: Recipe, _ other: Recipe) -> Recipe {
        var kept = kept
        let tags = Set(kept.tags.map { $0.lowercased() })
        kept.tags += other.tags.filter { !tags.contains($0.lowercased()) }
        if kept.summary.isEmpty { kept.summary = other.summary }
        if kept.notes.isEmpty {
            kept.notes = other.notes
        } else if !kept.notes.contains(other.notes), !other.notes.isEmpty {
            kept.notes += "\n\n" + other.notes
        }
        kept.servings = kept.servings ?? other.servings
        kept.prepMinutes = kept.prepMinutes ?? other.prepMinutes
        kept.cookMinutes = kept.cookMinutes ?? other.cookMinutes
        kept.sourceURL = kept.sourceURL ?? other.sourceURL
        if kept.sourceURL == other.sourceURL { kept.sourceName = kept.sourceName ?? other.sourceName }
        kept.imageURL = kept.imageURL ?? other.imageURL
        kept.rating = kept.rating ?? other.rating
        kept.isFavorite = kept.isFavorite || other.isFavorite
        if other.wantToCook, !kept.wantToCook { (kept.wantToCook, kept.queuedAt) = (true, other.queuedAt) }
        kept.timeline += other.timeline.filter { event in !kept.timeline.contains { $0.date == event.date && $0.note == event.note } }
        if kept.ingredientSections.isEmpty { kept.ingredientSections = other.ingredientSections }
        if kept.stepTimestamps.isEmpty { kept.stepTimestamps = other.stepTimestamps }
        if kept.stepImages.compactMap({ $0 }).isEmpty { kept.stepImages = other.stepImages }
        kept.unknownFields.fill(from: other.unknownFields)
        return kept
    }

    private static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }
}
