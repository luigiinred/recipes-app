import Foundation

public struct Library: Sendable {
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    public var recipes: RecipeStore { RecipeStore(directory: root.appendingPathComponent("Recipes")) }
    public var mealPlan: DocumentStore<MealPlanEntry> { DocumentStore(directory: root.appendingPathComponent("Calendar")) }
    public var upNextNotes: DocumentStore<UpNextNote> { DocumentStore(directory: root.appendingPathComponent("UpNext")) }
    public var images: RecipeImageStore { RecipeImageStore(directory: root.appendingPathComponent("Images")) }
    public var stepImages: RecipeImageStore { RecipeImageStore(directory: root.appendingPathComponent("StepImages")) }
    public var feeds: DocumentStore<Feed> { DocumentStore(directory: root.appendingPathComponent("Feeds")) }
    public var groceries: DocumentStore<GroceryItem> { DocumentStore(directory: root.appendingPathComponent("Groceries")) }
    public var categoryOrder: CategoryOrderStore { CategoryOrderStore(url: root.appendingPathComponent("CategoryOrder.json")) }

    @discardableResult
    public func add(_ result: ImportResult) throws -> Recipe {
        var recipe = result.recipe
        recipe.tags = RecipeTags.standardized(recipe.tags + RecipeTags.matching(try recipes.list().flatMap(\.tags), for: recipe))
        recipe.stepImages = try recipe.steps.indices.map { index in
            guard result.stepImageData.indices.contains(index), let data = result.stepImageData[index] else { return nil }
            let id = UUID()
            try stepImages.save(data, for: id)
            return id
        }
        let saved = try recipes.save(recipe)
        if let data = result.imageData { try images.save(data, for: saved.id) }
        return saved
    }

    public func deleteRecipe(_ recipe: Recipe) throws {
        try recipes.delete(recipe)
        try images.delete(for: recipe.id)
        for id in recipe.stepImages.compactMap({ $0 }) { try stepImages.delete(for: id) }
        for entry in try mealPlan.list() where entry.recipeID == recipe.id { try mealPlan.delete(entry) }
    }
}
