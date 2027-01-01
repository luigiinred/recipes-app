import Foundation

/// One step, known by its words as well as its place, so it's still found after the steps around it change.
public struct StepTarget: Hashable, Sendable {
    public let recipeID: UUID
    public let index: Int
    let text: String
    let count: Int

    public init?(_ recipe: Recipe, index: Int) {
        guard recipe.steps.indices.contains(index) else { return nil }
        recipeID = recipe.id
        self.index = index
        text = recipe.steps[index]
        count = recipe.steps.count
    }
}

extension Recipe {
    /// Where a step is now. Reworded with no steps added or removed, it's still in its old place.
    func index(of step: StepTarget) -> Int? {
        if let match = steps.indices.filter({ steps[$0] == step.text }).min(by: { abs($0 - step.index) < abs($1 - step.index) }) { return match }
        return steps.count == step.count && steps.indices.contains(step.index) ? step.index : nil
    }
}

public struct StepPhotoChange: Sendable {
    public let step: StepTarget
    public let previous: Data?
    /// False when the photo that was replaced isn't on this device to put back.
    public let canUndo: Bool
}

extension Library {
    /// Sets or, with nil, removes one step's photo on the recipe as it's stored now, which can be newer than the one `shown`.
    @discardableResult
    public func setStepPhoto(_ photo: Data?, for step: StepTarget, of shown: Recipe) throws -> StepPhotoChange {
        var recipe = try recipes.stored(shown)
        guard let index = recipe.index(of: step) else { throw RecipeError.invalid("That step isn't in the recipe anymore.") }
        let old = recipe.stepImage(forStep: index)
        let previous = old.flatMap { FileIO.readIfLocal(stepImages.fileURL(for: $0)) }
        let id = UUID()
        recipe.stepImages += Array(repeating: nil, count: max(0, recipe.steps.count - recipe.stepImages.count))
        recipe.stepImages[index] = id
        // Saving can split or drop steps, so the photo's place is read back afterward.
        recipe = recipe.standardized()
        guard let place = recipe.stepImages.firstIndex(of: id), let changed = StepTarget(recipe, index: place) else {
            throw RecipeError.invalid("That step is empty.")
        }
        if let photo { try stepImages.save(photo, for: id) } else { recipe.stepImages[place] = nil }
        do {
            try recipes.save(recipe)
        } catch {
            if photo != nil { try? stepImages.delete(for: id) }
            throw error
        }
        if let old, !recipe.stepImages.contains(old) { try? stepImages.delete(for: old) }
        return StepPhotoChange(step: changed, previous: previous, canUndo: old == nil || previous != nil)
    }
}
