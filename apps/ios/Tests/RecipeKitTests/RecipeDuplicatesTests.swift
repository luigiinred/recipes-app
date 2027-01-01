import XCTest
@testable import RecipeKit

final class RecipeDuplicatesTests: XCTestCase {
    private var library: Library!

    override func setUp() { library = Library(root: FileManager.default.temporaryDirectory.appendingPathComponent("duplicates-\(UUID().uuidString)")) }
    override func tearDown() { try? FileManager.default.removeItem(at: library.root) }

    private func eggrolls(_ title: String = "Eggrolls", tags: [String] = [], notes: String = "") -> Recipe {
        Recipe(title: title, ingredients: ["1 lb chicken"], steps: ["Fry."], tags: tags, notes: notes)
    }

    func testTheCopyWithAPhotoStaysAndGetsWhatTheOthersHad() throws {
        let plain = try library.recipes.save(eggrolls(tags: ["Dinner"], notes: "Double it."))
        let photo = try library.recipes.save(eggrolls("Eggrolls (1)", tags: ["Family"]))
        try library.images.save(Data([1]), for: photo.id)
        try library.mealPlan.save(MealPlanEntry(recipeID: plain.id, title: "Eggrolls", day: "2027-01-02", meal: .dinner))

        XCTAssertEqual(try library.removeDuplicates(), 1)
        let kept = try XCTUnwrap(library.recipes.list().first)
        XCTAssertEqual(try library.recipes.list().count, 1)
        XCTAssertEqual(kept.id, photo.id)
        XCTAssertEqual(Set(kept.tags), ["Dinner", "Family"])
        XCTAssertEqual(kept.notes, "Double it.")
        XCTAssertEqual(try library.mealPlan.list().map(\.recipeID), [photo.id])
        XCTAssertEqual(try library.removeDuplicates(), 0)
    }

    func testStepPhotosTheKeptCopyTakesOverAreNotDeleted() throws {
        let id = UUID()
        try library.stepImages.save(Data([1]), for: id)
        var withStep = eggrolls("Eggrolls (1)")
        withStep.stepImages = [id]
        try library.recipes.save(withStep)
        try library.recipes.save(eggrolls())
        try library.removeDuplicates()
        XCTAssertEqual(try library.recipes.list().first?.stepImages, [id])
        XCTAssertNotNil(library.stepImages.data(for: id))
    }

    func testDifferentRecipesWithOneTitleAreNotDuplicates() throws {
        try library.recipes.save(Recipe(title: "Chili", ingredients: ["beef"]))
        try library.recipes.save(Recipe(title: "Chili", ingredients: ["beans"]))
        try library.recipes.save(Recipe(title: "Tacos", notes: "Friday"))
        try library.recipes.save(Recipe(title: "Tacos", notes: "With Sam"))
        XCTAssertEqual(try library.removeDuplicates(), 0)
    }

    func testMealiesEmptyRecipesGoOnlyWhenTheRealOneIsHere() throws {
        func empty(_ title: String) -> Recipe { Recipe(title: title, ingredients: ["1 Cup Flour"], steps: ["Recipe steps as well as other fields in the recipe page"]) }
        try library.recipes.save(eggrolls())
        try library.recipes.save(empty("Eggrolls (1)"))
        try library.recipes.save(empty("Bread"))
        XCTAssertEqual(try library.removeDuplicates(), 1)
        XCTAssertEqual(try library.recipes.list().map(\.title), ["Bread", "Eggrolls"])
    }

    func testErasingLeavesOnlyFeeds() throws {
        let recipe = try library.recipes.save(eggrolls())
        try library.images.save(Data([1]), for: recipe.id)
        try library.mealPlan.save(MealPlanEntry(title: "Leftovers", day: "2027-01-02", meal: .dinner))
        try library.upNextNotes.save(UpNextNote(title: "Eggs"))
        try library.groceries.save(GroceryItem(name: "milk"))
        let feeds = library.feeds.directory.appendingPathComponent("feed.json")
        try FileManager.default.createDirectory(at: library.feeds.directory, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: feeds)
        try library.eraseAll()
        XCTAssertEqual(try library.recipes.list().count, 0)
        XCTAssertEqual(try library.mealPlan.list().count + library.upNextNotes.list().count + library.groceries.list().count, 0)
        XCTAssertNil(library.images.data(for: recipe.id))
        XCTAssertTrue(FileManager.default.fileExists(atPath: feeds.path))
    }
}
