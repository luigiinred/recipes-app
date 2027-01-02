import XCTest
@testable import RecipeKit

final class RecipeStoreTests: XCTestCase {
    private var directory: URL!

    override func setUp() {
        directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    }

    override func tearDown() {
        try? FileManager.default.removeItem(at: directory)
    }

    func testSaveListDelete() throws {
        let store = RecipeStore(directory: directory)
        let saved = try store.save(Recipe(title: "  Pancakes ", ingredients: ["flour"]))
        XCTAssertEqual(saved.title, "Pancakes")
        XCTAssertEqual(try store.list().map(\.title), ["Pancakes"])
        try store.delete(saved)
        XCTAssertTrue(try store.list().isEmpty)
    }

    func testMakersNameIsKeptAndOlderFilesReadWithoutOne() throws {
        let store = RecipeStore(directory: directory)
        try store.save(Recipe(title: "Soup", sourceURL: "https://example.com/soup", sourceName: "Salt and Stove"))
        XCTAssertEqual(try store.list().first?.sourceName, "Salt and Stove")
        let plain = try RecipeCoding.makeEncoder().encode(Recipe(title: "Toast"))
        XCTAssertFalse(String(decoding: plain, as: UTF8.self).contains("sourceName"))
        XCTAssertNil(try RecipeCoding.makeDecoder().decode(Recipe.self, from: plain).sourceName)
    }

    func testListHandsOverRecipesBeforeItFinishes() throws {
        let store = RecipeStore(directory: directory)
        for index in 0..<30 { try store.save(Recipe(title: "Recipe \(index)")) }
        var batches: [Int] = []
        let all = try store.list(found: { batches.append($0.count) })
        XCTAssertEqual(batches, [1, 10, 20, 30])
        XCTAssertEqual(all.count, 30)
    }

    func testListReadsWithoutCoordinationForAFirstLook() throws {
        let store = RecipeStore(directory: directory)
        try store.save(Recipe(title: "Pancakes"))
        XCTAssertEqual(try store.list(coordinated: false).map(\.title), ["Pancakes"])
    }

    func testRememberedLibraryIsUsedOnlyWhileItsFolderExists() throws {
        let defaults = UserDefaults(suiteName: UUID().uuidString)!
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        RecipeLocation.remember(RecipeLocation.Resolved(root: directory, isICloud: true), defaults: defaults)
        XCTAssertEqual(RecipeLocation.rememberedForApp(defaults: defaults)?.root.path, directory.path)
        try FileManager.default.removeItem(at: directory)
        XCTAssertNil(RecipeLocation.rememberedForApp(defaults: defaults))
    }

    func testListReportsProgressPerFileIncludingPlaceholders() throws {
        let store = RecipeStore(directory: directory)
        try store.save(Recipe(title: "Pancakes"))
        try store.save(Recipe(title: "Waffles"))
        try Data().write(to: directory.appendingPathComponent(".\(UUID().uuidString.lowercased()).json.icloud"))
        try Data().write(to: directory.appendingPathComponent("notes.txt"))
        var reports: [[Int]] = []
        XCTAssertEqual(try store.list { reports.append([$0, $1]) }.count, 2)
        XCTAssertEqual(reports, [[0, 3], [1, 3], [2, 3], [3, 3]])
    }

    func testRejectsEmptyTitle() {
        XCTAssertThrowsError(try RecipeStore(directory: directory).save(Recipe(title: "  ")))
    }

    func testFindByIdPrefixTitleAndSubstring() throws {
        let store = RecipeStore(directory: directory)
        let soup = try store.save(Recipe(title: "Tomato Soup"))
        _ = try store.save(Recipe(title: "Tomato Tart"))
        XCTAssertEqual(try store.find("tomato soup").id, soup.id)
        XCTAssertEqual(try store.find(String(soup.id.uuidString.prefix(8))).id, soup.id)
        XCTAssertEqual(try store.find("soup").id, soup.id)
        XCTAssertThrowsError(try store.find("tomato")) { error in
            guard case RecipeError.ambiguous = error else { return XCTFail("\(error)") }
        }
        XCTAssertThrowsError(try store.find("pizza"))
    }

    func testMinimalJSONDecodes() throws {
        let data = Data(#"{"title":"Toast","createdAt":"2026-01-01T10:00:00.123Z"}"#.utf8)
        let recipe = try RecipeCoding.makeDecoder().decode(Recipe.self, from: data)
        XCTAssertEqual(recipe.title, "Toast")
        XCTAssertTrue(recipe.ingredients.isEmpty)
    }

    func testSearchMatchesIngredientsAndTags() {
        let recipe = Recipe(title: "Toast", ingredients: ["sourdough bread"], tags: ["breakfast"])
        XCTAssertTrue(recipe.matches("bread breakfast"))
        XCTAssertFalse(recipe.matches("butter"))
    }
}
