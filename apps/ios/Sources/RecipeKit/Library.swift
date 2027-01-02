import Foundation

public struct Library: Sendable {
    public let root: URL
    public let recipes: RecipeStore
    public let mealPlan: DocumentStore<MealPlanEntry>
    public let upNextNotes: DocumentStore<UpNextNote>
    public let images: RecipeImageStore
    public let stepImages: RecipeImageStore
    public let feeds: DocumentStore<Feed>
    public let groceries: DocumentStore<GroceryItem>
    public let categoryOrder: CategoryOrderStore
    public let shelfGroups: ShelfGroupStore

    public init(root: URL) {
        self.root = root
        recipes = RecipeStore(directory: root.appendingPathComponent("Recipes"))
        mealPlan = DocumentStore(directory: root.appendingPathComponent("Calendar"))
        upNextNotes = DocumentStore(directory: root.appendingPathComponent("UpNext"))
        images = RecipeImageStore(directory: root.appendingPathComponent("Images"))
        stepImages = RecipeImageStore(directory: root.appendingPathComponent("StepImages"))
        feeds = DocumentStore(directory: root.appendingPathComponent("Feeds"))
        groceries = DocumentStore(directory: root.appendingPathComponent("Groceries"))
        categoryOrder = CategoryOrderStore(url: root.appendingPathComponent("CategoryOrder.json"))
        shelfGroups = ShelfGroupStore(url: root.appendingPathComponent("ShelfGroups.json"))
    }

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

    public func duplicates() throws -> [RecipeDuplicates.Group] {
        let recipes = try recipes.list()
        let photos = Set(recipes.map(\.id).filter { FileManager.default.fileExists(atPath: images.fileURL(for: $0).path) })
        return RecipeDuplicates.groups(in: recipes, withPhotos: photos)
    }

    /// Keeps the best copy of each recipe and moves the others' photo and planned meals to it. Returns how many were removed.
    @discardableResult
    public func removeDuplicates() throws -> Int {
        let groups = try duplicates()
        let plan = try mealPlan.list()
        for group in groups {
            let removed = Set(group.removed.map(\.id))
            if let id = group.photoFrom { try images.save(FileIO.read(images.fileURL(for: id)), for: group.kept.id) }
            try recipes.save(group.kept)
            for var entry in plan where entry.recipeID.map(removed.contains) == true {
                entry.recipeID = group.kept.id
                entry.updatedAt = Date()
                try mealPlan.save(entry)
            }
            let inUse = Set(group.kept.stepImages.compactMap { $0 })
            for var copy in group.removed {
                copy.stepImages.removeAll { $0.map(inUse.contains) ?? true }
                try deleteRecipe(copy)
            }
        }
        return groups.reduce(0) { $0 + $1.removed.count }
    }

    /// Deletes every recipe, photo, planned meal, Up Next note and grocery item. Followed feeds stay.
    public func eraseAll() throws {
        for directory in [mealPlan.directory, upNextNotes.directory, groceries.directory, recipes.directory, images.directory, stepImages.directory] {
            guard FileManager.default.fileExists(atPath: directory.path) else { continue }
            for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil) { try FileIO.remove(url) }
        }
    }

    /// A rename as it was written, with what it takes to put it back.
    public struct CategoryRename: Sendable {
        fileprivate var tags: [UUID: (before: [String], after: [String])] = [:]
        fileprivate var order: (before: [String], after: [String])
        fileprivate var groups: (before: ShelfGroups, after: ShelfGroups)?
    }

    /// Moves every tag in `path`, and beneath it, to `destination`. Recipes are read again first, so an edit another device made is kept.
    public func renameCategory(_ path: String, to destination: String) throws -> CategoryRename {
        let order = categoryOrder.load()
        var rename = CategoryRename(order: (order, RecipeTags.standardized(order.map { CategoryTree.rename($0, from: path, to: destination) })))
        for var recipe in try recipes.list() where recipe.tags.contains(where: { CategoryTree.tag($0, isIn: path) }) {
            let before = recipe.tags
            recipe.tags = RecipeTags.standardized(before.map { CategoryTree.rename($0, from: path, to: destination) })
            guard recipe.tags != before else { continue }
            try recipes.save(recipe)
            rename.tags[recipe.id] = (before, recipe.tags)
        }
        if rename.order.after != order { try categoryOrder.save(rename.order.after) }
        // The recipes have moved by now, and groups that can't be reached mustn't make that look undone.
        try? shelfGroups.update { groups in
            let before = groups
            groups.rename(path, to: destination)
            if groups != before { rename.groups = (before, groups) }
        }
        return rename
    }

    /// Puts back the tags of each recipe that hasn't been filed differently since.
    public func undo(_ rename: CategoryRename) throws {
        for var recipe in try recipes.list() {
            guard let tags = rename.tags[recipe.id], recipe.tags == tags.after else { continue }
            recipe.tags = tags.before
            try recipes.save(recipe)
        }
        if rename.order.after != rename.order.before, categoryOrder.load() == rename.order.after { try categoryOrder.save(rename.order.before) }
        if let groups = rename.groups { try? shelfGroups.update { if $0 == groups.after { $0 = groups.before } } }
    }

    public func deleteRecipe(_ recipe: Recipe) throws {
        try recipes.delete(recipe)
        try images.delete(for: recipe.id)
        for id in recipe.stepImages.compactMap({ $0 }) { try stepImages.delete(for: id) }
        for entry in try mealPlan.list() where entry.recipeID == recipe.id { try mealPlan.delete(entry) }
    }
}
