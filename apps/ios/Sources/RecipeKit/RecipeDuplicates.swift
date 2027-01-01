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
        var fields = [baseTitle(recipe.title), recipe.ingredients.map(normalized).joined(separator: "\n"), recipe.steps.map(normalized).joined(separator: "\n")]
        if recipe.isIdea { fields += [normalized(recipe.summary), normalized(recipe.notes), recipe.sourceURL ?? ""] }
        return fields.joined(separator: "\u{1F}")
    }

    private static func normalized(_ text: String) -> String {
        text.split(whereSeparator: \.isWhitespace).joined(separator: " ").lowercased()
    }
}
