import RecipeKit
import SwiftUI

extension EnvironmentValues {
    /// Replaces the line under a recipe's title where a page knows better what to say, such as why the recipe matched.
    @Entry var recipeNotes: [String]?
}

extension HomeFilter {
    /// Time first, then why the recipe is here: the facts asked for, or the shelf it's on.
    func notes(for recipe: Recipe, facts: [UUID: [RecipeFact]], shelves: Set<String>, showsShelf: Bool) -> [String] {
        let time = recipe.totalMinutes.map(RecipeDetailView.duration)
        let found = self.facts(of: recipe, facts).map(\.label)
        let why = found.isEmpty ? (showsShelf ? Self.shelfNote(recipe, in: scope, shelves: shelves) : nil) : found.joined(separator: ", ")
        return [time, why].compactMap { $0 }
    }

    /// What to say under results that were partly guessed, from the facts each was found by.
    static func guessNote(_ results: [[RecipeFact]]) -> String? {
        let guessed = results.filter { $0.contains(where: \.isGuess) }
        guard !guessed.isEmpty else { return nil }
        let names = Set(guessed.flatMap { $0.filter(\.isGuess) })
        let isOne = guessed.count == 1
        let subject = results.count == 1 ? "This" : "\(guessed.count) of these"
        let claim: String
        if names.count == 1, let fact = names.first {
            claim = (isOne ? "only looks " : "only look ") + (fact.kind == .diet ? "" : "like ") + fact.name.lowercased()
        } else {
            claim = isOne ? "is partly a guess" : "are partly guesses"
        }
        return "\(subject) \(claim), going by \(isOne ? "its" : "their") \(names.allSatisfy { $0.kind == .diet } ? "" : "title and ")ingredients. Check the recipe if it matters."
    }

    /// `shelves` holds the lowercased names of the top-level tags that are shelves. The section on a shelf's own page; elsewhere the shelf.
    static func shelfNote(_ recipe: Recipe, in scope: RecipeCollection, shelves: Set<String>) -> String? {
        var names: [String] = []
        for tag in recipe.tags {
            let parts = CategoryTree.components(tag)
            if case .category(let path) = scope {
                guard CategoryTree.tag(tag, isIn: path) else { continue }
                let rest = parts.dropFirst(CategoryTree.components(path).count)
                if let name = rest.first, !names.contains(name) { names.append(name) }
            } else if let root = parts.first, !names.contains(root), shelves.contains(root.lowercased()) {
                names.append(root)
            }
        }
        return names.isEmpty ? nil : names.prefix(2).joined(separator: ", ")
    }
}

struct ShelfChip: ViewModifier {
    @Environment(\.appearance) private var appearance
    let isOn: Bool

    func body(content: Content) -> some View {
        content
            .appFont(.subheadline, weight: .semibold)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .foregroundStyle(isOn ? AnyShapeStyle(appearance.canvas.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.background)) : AnyShapeStyle(Color.primary))
            .background(isOn ? AnyShapeStyle(Color.primary) : AnyShapeStyle(.well), in: Capsule())
            .contentShape(Rectangle().inset(by: -4))
    }
}

extension View {
    /// A capsule to pick, 36 tall with a 44 point target: solid once picked.
    func shelfChip(isOn: Bool) -> some View { modifier(ShelfChip(isOn: isOn)) }
}
