import Foundation
import RecipeKit

/// The recipes, week plan and groceries shown in the App Store screenshots, bundled in `ScreenshotData`.
struct ScreenshotLibrary {
    var recipes: [Recipe]
    var images: [UUID: Data]
    var plan: [MealPlanEntry]
    var groceries: [GroceryItem]

    private struct File: Decodable {
        struct Photo: Decodable { let slug: String }
        struct Planned: Decodable { let weekday: Int, title: String, meal: Meal }
        struct Grocery: Decodable { let text: String, checked: Bool }
        let recipes: [Recipe]
        let photos: [Photo]
        let ideas: [String]
        let plan: [Planned]
        let groceries: [Grocery]

        enum CodingKeys: CodingKey { case recipes, ideas, plan, groceries }

        init(from decoder: Decoder) throws {
            let values = try decoder.container(keyedBy: CodingKeys.self)
            recipes = try values.decode([Recipe].self, forKey: .recipes)
            photos = try values.decode([Photo].self, forKey: .recipes)
            ideas = try values.decode([String].self, forKey: .ideas)
            plan = try values.decode([Planned].self, forKey: .plan)
            groceries = try values.decode([Grocery].self, forKey: .groceries)
        }
    }

    /// Plans the week that contains `now`. IDs are fixed, so adding the set again replaces it.
    init(now: Date = Date(), calendar: Calendar = .current, bundle: Bundle = .main) throws {
        guard let folder = bundle.url(forResource: "ScreenshotData", withExtension: nil) else {
            throw RecipeError.invalid("The screenshot recipes aren't in this build.")
        }
        let file = try RecipeCoding.makeDecoder().decode(File.self, from: Data(contentsOf: folder.appendingPathComponent("library.json")))
        let id = { (group: Int, index: Int) in UUID(uuidString: String(format: "%08d-0000-0000-0000-%012d", group, index))! }

        // The first recipe is the newest, ahead of the ideas.
        let ideas = file.ideas.enumerated().map { Recipe(id: id(51_000_000, $0), title: $1) }
        recipes = (file.recipes + ideas).enumerated().map { index, recipe in
            var recipe = recipe
            recipe.createdAt = now.addingTimeInterval(-60 * Double(index))
            recipe.updatedAt = now
            return recipe
        }
        images = try Dictionary(uniqueKeysWithValues: zip(file.recipes, file.photos).map { recipe, photo in
            (recipe.id, try Data(contentsOf: folder.appendingPathComponent("photos/\(photo.slug).jpg")))
        })

        let sunday = calendar.date(byAdding: .day, value: 1 - calendar.component(.weekday, from: now), to: now)!
        let idsByTitle = Dictionary(recipes.map { ($0.title, $0.id) }, uniquingKeysWith: { first, _ in first })
        plan = file.plan.enumerated().map { index, entry in
            MealPlanEntry(
                id: id(52_000_000, index), recipeID: idsByTitle[entry.title], title: entry.title,
                day: DayKey.string(from: calendar.date(byAdding: .day, value: entry.weekday, to: sunday)!), meal: entry.meal,
                createdAt: now, updatedAt: now
            )
        }
        groceries = file.groceries.enumerated().map { index, grocery in
            var item = GroceryItem(parsing: grocery.text)
            item.id = id(53_000_000, index)
            item.isChecked = grocery.checked
            item.createdAt = now.addingTimeInterval(Double(index))
            item.updatedAt = item.createdAt
            return item
        }
    }
}
