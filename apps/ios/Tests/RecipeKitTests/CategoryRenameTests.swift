import XCTest
@testable import RecipeKit

final class CategoryRenameTests: XCTestCase {
    private var root: URL!
    private var library: Library!

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        library = Library(root: root)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func fill(_ recipes: [String: [String]]) throws {
        for (title, tags) in recipes { try library.recipes.save(Recipe(title: title, ingredients: ["salt"], steps: ["Cook."], tags: tags)) }
    }

    private func tags() throws -> [String: [String]] {
        Dictionary(uniqueKeysWithValues: try library.recipes.list().map { ($0.title, $0.tags) })
    }

    func testEverythingBeneathComesAlongAndNothingElseMoves() throws {
        try fill(["Stew": ["Dinner/Soups/Thick", "Vegan"], "Roast": ["dinner", "Dinnertime"], "Toast": ["Breakfast/Dinner"], "Plain": []])
        try library.categoryOrder.save(["Breakfast", "Dinner", "Dinner/Soups"])
        _ = try library.renameCategory("Dinner", to: "Supper")
        XCTAssertEqual(try tags(), ["Stew": ["Supper/Soups/Thick", "Vegan"], "Roast": ["Supper", "Dinnertime"], "Toast": ["Breakfast/Dinner"], "Plain": []])
        XCTAssertEqual(library.categoryOrder.load(), ["Breakfast", "Supper", "Supper/Soups"])
    }

    func testASectionKeepsItsShelf() throws {
        try fill(["Stew": ["Dinner/Soups", "Lunch/Soups"]])
        let tree = CategoryTree.build(from: ["Dinner/Soups", "Lunch/Soups"])
        XCTAssertEqual(CategoryTree.destination(renaming: "Dinner/Soups", to: "Stews", in: tree), "Dinner/Stews")
        _ = try library.renameCategory("Dinner/Soups", to: "Dinner/Stews")
        XCTAssertEqual(try tags(), ["Stew": ["Dinner/Stews", "Lunch/Soups"]])
    }

    func testJoiningAnotherTagAndUndoingTellsThemApartAgain() throws {
        let before = ["Both": ["Mains/Pasta", "Dinner/Pasta", "Mains"], "One": ["mains"], "Other": ["Dinner"]]
        try fill(before)
        try library.categoryOrder.save(["Mains", "Dinner"])
        let rename = try library.renameCategory("Mains", to: "Dinner")
        XCTAssertEqual(try tags(), ["Both": ["Dinner/Pasta", "Dinner"], "One": ["Dinner"], "Other": ["Dinner"]])
        XCTAssertEqual(library.categoryOrder.load(), ["Dinner"])
        try library.undo(rename)
        XCTAssertEqual(try tags(), before)
        XCTAssertEqual(library.categoryOrder.load(), ["Mains", "Dinner"])
    }

    func testUndoLeavesARecipeFiledSince() throws {
        try fill(["Stew": ["Mains"]])
        let rename = try library.renameCategory("Mains", to: "Dinner")
        var stew = try library.recipes.find("Stew")
        stew.tags.append("Freezer")
        try library.recipes.save(stew)
        try library.undo(rename)
        XCTAssertEqual(try tags(), ["Stew": ["Dinner", "Freezer"]])
    }

    func testOnlyCapitalsAndNestingIntoItself() throws {
        try fill(["Stew": ["dinner", "dinner/Soups"]])
        _ = try library.renameCategory("dinner", to: "Dinner")
        XCTAssertEqual(try tags(), ["Stew": ["Dinner", "Dinner/Soups"]])
        _ = try library.renameCategory("Dinner", to: "Dinner/Weeknight")
        XCTAssertEqual(try tags(), ["Stew": ["Dinner/Weeknight", "Dinner/Weeknight/Soups"]])
    }

    func testANewNameTakesTheSpellingAlreadyInUse() {
        let tree = CategoryTree.build(from: ["Dinner/Pasta", "Mains"])
        XCTAssertEqual(CategoryTree.destination(renaming: "Mains", to: " dinner ", in: tree), "Dinner")
        XCTAssertEqual(CategoryTree.destination(renaming: "Mains", to: "MAINS", in: tree), "MAINS")
        XCTAssertNil(CategoryTree.destination(renaming: "Mains", to: "Mains", in: tree))
        XCTAssertNil(CategoryTree.destination(renaming: "Mains", to: " / ", in: tree))
    }
}
