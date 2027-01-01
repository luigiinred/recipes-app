import Foundation
import RecipeKit
import Testing
@testable import Recipes

@MainActor
struct BrowseTests {
    private let tagged = Recipe(title: "Tomato Soup", cookMinutes: 45, ingredients: ["tomatoes", "basil"], steps: ["Simmer."], tags: ["Dinner/Soups", "Vegetarian"])
    private let guessed = Recipe(title: "Shakshuka", cookMinutes: 30, ingredients: ["eggs", "tomatoes"], steps: ["Simmer."], tags: ["Breakfast"])
    private let meat = Recipe(title: "Beef Chili", cookMinutes: 120, ingredients: ["ground beef", "beans"], steps: ["Simmer."], tags: ["Dinner"])
    private var recipes: [Recipe] { [tagged, guessed, meat] }
    private var facts: [UUID: [RecipeFact]] { Dictionary(uniqueKeysWithValues: recipes.map { ($0.id, RecipeTags.facts(for: $0)) }) }

    private func titles(_ change: (inout HomeFilter) -> Void) -> [String] {
        var filter = HomeFilter()
        change(&filter)
        return filter.apply(recipes, style: .favorites, facts: facts).map(\.title)
    }

    @Test("a fact finds tagged recipes and guesses, while a tag stays exact")
    func factsFindGuesses() {
        #expect(titles { $0.guessed = ["Vegetarian"] } == ["Tomato Soup", "Shakshuka"])
        #expect(titles { $0.tags = ["Vegetarian"] } == ["Tomato Soup"])
        #expect(titles { $0.guessed = ["Vegetarian"]; $0.scope = .category("Dinner") } == ["Tomato Soup"])
    }

    @Test("every time in the sentence includes recipes that take exactly that long", arguments: [(30, 1), (45, 2), (120, 3)])
    func times(limit: Int, count: Int) {
        #expect(titles { $0.maxMinutes = limit }.count == count)
        #expect(HomeFilter().limitsTime == false)
    }

    @Test("choices count what each would leave")
    func choices() {
        var filter = HomeFilter()
        filter.scope = .category("Dinner")
        let choices = BrowseChoices(recipes: recipes, facts: facts, filter: filter, style: .favorites)
        #expect(choices.facts["Vegetarian"]?.all == 1)
        #expect(choices.facts["Vegetarian"]?.guessed == 0)
        #expect(choices.shelves["dinner"] == 2)
        #expect(choices.shelves["dinner/soups"] == 1)
        #expect(choices.shelves["breakfast"] == 1)
        #expect(choices.times[45] == 1)
        #expect(choices.times[15] == 0)
    }

    @Test("a guess always says so")
    func guesses() {
        let real = RecipeTags.facts(for: tagged).filter { $0.name == "Vegetarian" }
        let guess = RecipeTags.facts(for: guessed).filter { $0.name == "Vegetarian" }
        #expect(guess.map(\.label) == ["Looks vegetarian"])
        #expect(HomeFilter.guessNote([real]) == nil)
        #expect(HomeFilter.guessNote([real, guess]) == "1 of these only looks vegetarian, going by its ingredients. Check the recipe if it matters.")
        #expect(HomeFilter.guessNote([real, guess, guess]) == "2 of these only look vegetarian, going by their ingredients. Check the recipe if it matters.")
    }

    @Test("what the sentence can't say stays in sight and can be taken off")
    func leftovers() {
        var filter = HomeFilter()
        filter.scope = .category("Dinner")
        filter.quick = [.notMade]
        filter.tags = ["Breakfast"]
        let tree = CategoryTree.build(from: recipes.flatMap(\.tags), order: [])
        for leftover in filter.leftovers(in: tree, kinds: TagKinds(), style: .favorites) { leftover.remove(&filter) }
        #expect(filter.quick.isEmpty && filter.tags.isEmpty)
        #expect(filter.scope == .category("Dinner"))
    }

    @Test("a shelf looks the same after a newer recipe joins it, and not like the one before it")
    func shelfStyles() {
        func styles(_ recipes: [Recipe]) -> [String: ShelfStyle] {
            ShelfStyle.assign(to: CategoryTree.build(from: recipes.flatMap(\.tags), order: []), recipes: recipes)
        }
        let before = styles(recipes)
        let after = styles([Recipe(title: "Lemon Chicken", ingredients: ["lemon", "chicken"], tags: ["Dinner"])] + recipes)
        #expect(before["dinner"] == after["dinner"])
        let same = (0..<20).map { Recipe(title: "Carrot \($0)", ingredients: ["carrots"], tags: [String(format: "Shelf %02d", $0)]) }
        let row = CategoryTree.build(from: same.flatMap(\.tags), order: [])
        let papers = { (styles: [String: ShelfStyle]) in row.map { styles[$0.path.lowercased()]!.paper } }(ShelfStyle.assign(to: row, recipes: same))
        #expect(zip(papers, papers.dropFirst()).allSatisfy { $0 != $1 })
    }

    @Test("filters and quick chips follow a renamed tag")
    func renamed() {
        var filter = HomeFilter()
        filter.scope = .category("Mains/Pasta")
        filter.tags = ["Mains", "Breakfast"]
        filter.guessed = ["Pasta"]
        filter.rename("Mains", to: "Dinner")
        #expect(filter.scope == .category("Dinner/Pasta"))
        #expect(filter.tags == ["Dinner", "Breakfast"])
        #expect(filter.guessed == ["Pasta"])
        #expect(QuickChip.renaming("Mains", to: "Dinner", in: "liked\ntag:Mains\ntag:Dinner\ntag:Mains/Soups") == "liked\ntag:Dinner\ntag:Dinner/Soups")
    }

    @Test("a rename on screen reaches the files, and undo puts them back")
    func renameRoundTrip() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: root) }
        let files = Library(root: root)
        for recipe in recipes { try files.recipes.save(recipe) }
        let model = RecipeLibrary(opening: files)
        await model.reload()
        // Another device's edit that this one hasn't read yet.
        var edited = try files.recipes.find("Beef Chili")
        edited.notes = "Needs salt"
        try files.recipes.save(edited)

        let undo = try #require(await model.renameCategory("Dinner", to: "Supper"))
        #expect(model.categoryTree.map(\.name) == ["Breakfast", "Supper", "Vegetarian"])
        #expect(try files.recipes.find("Beef Chili").notes == "Needs salt")
        await undo()
        #expect(try files.recipes.list().count == 3)
        #expect(try files.recipes.find("Tomato Soup").tags == ["Dinner/Soups", "Vegetarian"])
    }
}
