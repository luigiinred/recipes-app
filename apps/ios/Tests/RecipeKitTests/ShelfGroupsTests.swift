import XCTest
@testable import RecipeKit

final class ShelfGroupsTests: XCTestCase {
    private var root: URL!
    private var library: Library!
    private var file: URL { root.appendingPathComponent("ShelfGroups.json") }

    override func setUpWithError() throws {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        library = Library(root: root)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    private func write(_ text: String) throws { try Data(text.utf8).write(to: file) }
    private func text() throws -> String { try String(contentsOf: file, encoding: .utf8) }
    private func recipe(_ title: String, _ tags: String...) -> Recipe { Recipe(title: title, tags: tags) }

    // MARK: The file

    func testALibraryWithoutTheFileIsAutomaticAndGetsNone() throws {
        XCTAssertEqual(try library.shelfGroups.load(), ShelfGroups())
        XCTAssertNil(try library.shelfGroups.load().chosen(for: "Picnic"))
        try library.recipes.save(recipe("Stew", "Dinner"))
        _ = try library.renameCategory("Dinner", to: "Supper")
        try library.shelfGroups.update { $0.choose(nil, for: "Picnic") }
        XCTAssertFalse(FileManager.default.fileExists(atPath: file.path))
    }

    func testAChoiceIsKeptForItsShelfAlone() throws {
        try library.shelfGroups.update { $0.choose(["Soups", "Dinner/Pasta", "soups", "Picnic", " "], for: "Picnic") }
        try library.shelfGroups.update { $0.choose([], for: "Camping") }
        let groups = try library.shelfGroups.load()
        XCTAssertEqual(groups.chosen(for: "picnic"), ["Soups", "Dinner/Pasta"])
        XCTAssertEqual(groups.chosen(for: "Camping"), [])
        XCTAssertNil(groups.chosen(for: "Brunch"))
        try library.shelfGroups.update { $0.choose(nil, for: "PICNIC") }
        XCTAssertNil(try library.shelfGroups.load().chosen(for: "Picnic"))
        XCTAssertEqual(try library.shelfGroups.load().chosen(for: "Camping"), [])
    }

    func testAutomaticAndOneListKeepTheGroupsSomeoneChose() throws {
        try library.shelfGroups.update { $0.choose(["Soups", "Salads"], for: "Picnic") }
        try library.shelfGroups.update { $0.choose(nil, for: "Picnic") }
        XCTAssertNil(try library.shelfGroups.load().chosen(for: "Picnic"))
        XCTAssertEqual(try library.shelfGroups.load().kept(for: "picnic"), ["Soups", "Salads"])
        _ = try library.renameCategory("Salads", to: "Greens")
        try library.shelfGroups.update { $0.setGrouped(false, for: "Picnic") }
        XCTAssertEqual(try library.shelfGroups.load().chosen(for: "Picnic"), [])
        XCTAssertFalse(try library.shelfGroups.load().isGrouped("Picnic"))
        try library.shelfGroups.update { $0.setGrouped(true, for: "Picnic") }
        XCTAssertNil(try library.shelfGroups.load().chosen(for: "Picnic"))
        XCTAssertEqual(try library.shelfGroups.load().kept(for: "Picnic"), ["Soups", "Greens"])
        try library.shelfGroups.update { $0.setGrouped(false, for: "Camping") }
        XCTAssertEqual(try library.shelfGroups.load().chosen(for: "Camping"), [])
        try library.shelfGroups.update { $0.setGrouped(true, for: "Camping") }
        XCTAssertNil(try library.shelfGroups.load().chosen(for: "Camping"))
    }

    func testFieldsFromALaterVersionSurviveARewrite() throws {
        try write(#"{"layout":{"wide":[1,2]},"shelves":[{"shelf":"Picnic","automatic":false,"tags":["Soups"],"color":"red"},{"shelf":"Camping","automatic":true,"tags":[],"icon":7}]}"#)
        try library.shelfGroups.update { $0.choose(["Salads", "Soups"], for: "Picnic") }
        _ = try library.renameCategory("Camping", to: "Trips")
        let object = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        XCTAssertEqual((object["layout"] as? [String: [Int]]), ["wide": [1, 2]])
        let shelves = try XCTUnwrap(object["shelves"] as? [[String: Any]])
        XCTAssertEqual(shelves[0]["color"] as? String, "red")
        XCTAssertEqual(shelves[0]["tags"] as? [String], ["Salads", "Soups"])
        XCTAssertEqual(shelves[1]["icon"] as? Int, 7)
        XCTAssertEqual(shelves[1]["shelf"] as? String, "Trips")
    }

    func testADamagedFileIsAutomaticAndLeftAloneUntilSomeoneEdits() throws {
        for damaged in ["", "{", "[]", #"{"shelves":"none"}"#] {
            try write(damaged)
            XCTAssertEqual(try library.shelfGroups.load(), ShelfGroups())
            _ = try library.renameCategory("Dinner", to: "Supper")
            try library.shelfGroups.update { $0.choose(["Soups"], for: "Picnic") }
            XCTAssertEqual(try text(), damaged)
            try library.shelfGroups.update(replacesDamaged: true) { $0.choose(["Soups"], for: "Picnic") }
            XCTAssertEqual(try library.shelfGroups.load().chosen(for: "Picnic"), ["Soups"])
        }
    }

    func testAFileThatCannotBeReadIsNeverReplaced() throws {
        try FileManager.default.createDirectory(at: file, withIntermediateDirectories: true)
        XCTAssertThrowsError(try library.shelfGroups.load())
        XCTAssertThrowsError(try library.shelfGroups.update(replacesDamaged: true) { $0.choose(["Soups"], for: "Picnic") })
        try library.recipes.save(recipe("Stew", "Dinner"))
        try library.undo(library.renameCategory("Dinner", to: "Supper"))
        XCTAssertEqual(try library.recipes.list().map(\.tags), [["Dinner"]], "renaming a tag doesn't need the groups")
        var isFolder: ObjCBool = false
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path, isDirectory: &isFolder) && isFolder.boolValue)
    }

    func testNothingTakesItForARecipeAndEraseAllLeavesItLikeTheOrder() throws {
        try library.recipes.save(recipe("Stew", "Dinner"))
        try library.categoryOrder.save(["Dinner"])
        try library.shelfGroups.update { $0.choose(["Soups"], for: "Dinner") }
        let saved = try text()
        XCTAssertEqual(try library.recipes.listing().items.map(\.title), ["Stew"])
        XCTAssertEqual(try library.export().recipes.map(\.title), ["Stew"])
        XCTAssertFalse(String(decoding: try library.export().jsonData(), as: UTF8.self).contains("Soups"))
        XCTAssertFalse(ServerSync.directories.contains { ["", ".", "ShelfGroups.json"].contains($0.name) })
        try library.eraseAll()
        XCTAssertEqual(library.categoryOrder.load(), ["Dinner"])
        XCTAssertEqual(try text(), saved)
    }

    func testACopySavedBeforeGroupsStillOpens() throws {
        let snapshot = LibrarySnapshot(root: root, isICloud: false, recipes: [], mealPlan: [], upNextNotes: [], groceries: [], feeds: [], categoryOrder: [], imageStamps: [:], stepImageStamps: [:])
        let data = try JSONEncoder().encode(snapshot)
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("shelfGroups"))
        XCTAssertNil(try JSONDecoder().decode(LibrarySnapshot.self, from: data).shelfGroups)
    }

    // MARK: Tags that change

    func testRenamingATagRenamesItsGroupAndItsShelfAndUndoPutsThemBack() throws {
        try library.recipes.save(recipe("Stew", "Picnic", "Dinner/Soups"))
        try library.shelfGroups.update { $0.choose(["Dinner/Soups", "Salads"], for: "Picnic") }
        let rename = try library.renameCategory("Dinner", to: "Supper")
        XCTAssertEqual(try library.shelfGroups.load().chosen(for: "Picnic"), ["Supper/Soups", "Salads"])
        try library.undo(rename)
        XCTAssertEqual(try library.shelfGroups.load().chosen(for: "Picnic"), ["Dinner/Soups", "Salads"])
        _ = try library.renameCategory("Picnic", to: "Outdoors")
        XCTAssertEqual(try library.shelfGroups.load().chosen(for: "Outdoors"), ["Dinner/Soups", "Salads"])
        XCTAssertNil(try library.shelfGroups.load().chosen(for: "Picnic"))
    }

    func testUndoingARenameKeepsGroupsChosenSince() throws {
        try library.shelfGroups.update { $0.choose(["Soups"], for: "Picnic") }
        let rename = try library.renameCategory("Soups", to: "Stews")
        try library.shelfGroups.update { $0.choose(["Salads"], for: "Picnic") }
        try library.undo(rename)
        XCTAssertEqual(try library.shelfGroups.load().chosen(for: "Picnic"), ["Salads"])
    }

    func testJoiningTagsLeavesOneGroupAndNeverTheShelfItself() throws {
        var groups = ShelfGroups()
        groups.choose(["Soups", "Salads", "Stews"], for: "Picnic")
        groups.choose(["Bread"], for: "Camping")
        groups.rename("Stews", to: "Soups")
        XCTAssertEqual(groups.chosen(for: "Picnic"), ["Soups", "Salads"])
        groups.rename("Salads", to: "Picnic")
        XCTAssertEqual(groups.chosen(for: "Picnic"), ["Soups"])
        groups.rename("Camping", to: "Picnic")
        XCTAssertEqual(groups.chosen(for: "Picnic"), ["Soups"])
        XCTAssertEqual(groups.shelves.count, 1)
    }

    func testAGroupWhoseTagIsGoneShowsNothing() {
        let recipes = [recipe("Stew", "Picnic", "Soups"), recipe("Rolls", "Picnic")]
        let sections = ShelfSection.groups(recipes, under: ["Gone", "Soups"], rest: "Everything else")
        XCTAssertEqual(sections.map(\.title), ["Soups", "Everything else"])
        XCTAssertEqual(ShelfSection.groups(recipes, under: ["Gone"], rest: "Everything else").map(\.title), [nil])
        XCTAssertFalse(ShelfGrouping.candidates(recipes, on: "Picnic").contains { $0.tag == "Gone" })
    }

    // MARK: Splitting

    func testEachRecipeShowsOnceUnderItsFirstGroupAndKeepsItsOrder() {
        let recipes = [recipe("C", "Picnic", "Salads", "Soups"), recipe("A", "Picnic", "Dinner/Soups"), recipe("B", "Soups/Cold"), recipe("D", "Picnic"), recipe("E", "salads")]
        let sections = ShelfSection.groups(recipes, under: ["Soups", "Salads", "Dinner/Soups"], rest: "Everything else")
        XCTAssertEqual(sections.map { $0.recipes.map(\.title) }, [["C", "B"], ["E"], ["A"], ["D"]])
        XCTAssertEqual(sections.map(\.title), ["Soups", "Salads", "Dinner › Soups", "Everything else"])
        XCTAssertEqual(Set(sections.map(\.id)).count, 4)
    }

    func testOneGroupWithEverythingNeedsNoHeading() {
        XCTAssertEqual(ShelfSection.groups([recipe("A", "Soups"), recipe("B", "Soups")], under: ["Soups"], rest: "x").map(\.title), [nil])
        XCTAssertEqual(ShelfSection.groups([], under: ["Soups"], rest: "x"), [])
    }

    func testCandidatesCountNestedTagsAndLeaveOutTheShelf() {
        let recipes = [recipe("A", "Picnic", "Dinner/Soups", "Dinner/Pasta"), recipe("B", "picnic/Cold", "dinner")]
        XCTAssertEqual(ShelfGrouping.candidates(recipes, on: "Picnic").map { "\($0.tag.lowercased()) \($0.count)" },
                       ["dinner 2", "dinner/pasta 1", "dinner/soups 1", "picnic/cold 1"])
    }

    private func shelf(_ groups: [String: Int]) -> [Recipe] {
        groups.sorted { $0.key < $1.key }.flatMap { tag, count in (0..<count).map { Recipe(title: "\(tag) \($0)", tags: tag.isEmpty ? ["Picnic"] : ["Picnic", tag]) } }
    }

    private func automatic(_ recipes: [Recipe], _ shelves: [String] = ["Picnic", "Soups", "Salads", "Bread", "Sweets"]) -> [String] {
        ShelfGrouping.automatic(recipes, on: "Picnic", shelves: shelves)
    }

    func testAutomaticPicksWhatSplitsTheShelfInTheShelvesOrder() {
        XCTAssertEqual(automatic(shelf(["Bread": 6, "Soups": 4, "Sweets": 2, "": 5])), ["Soups", "Bread"])
        XCTAssertEqual(automatic(shelf(["Bread": 6, "Soups": 4, "": 5]), ["Bread", "Soups"]), ["Bread", "Soups"])
        XCTAssertEqual(automatic(shelf(["Bread": 6, "Vegan": 4, "": 5])), [], "one group and a fact isn't a split")
    }

    func testAutomaticStaysOutWhereItWouldNotHelp() {
        XCTAssertEqual(automatic(shelf(["Bread": 3, "Soups": 3])), [], "too few recipes")
        XCTAssertEqual(automatic(shelf(["Bread": 30, "Soups": 3])), [], "nearly all in one group")
        XCTAssertEqual(automatic(shelf(["Bread": 3, "Soups": 3, "": 30])), [], "nearly all left over")
        XCTAssertEqual(automatic(shelf(["": 36])), [], "no other tags")
        XCTAssertEqual(automatic([]), [])
        XCTAssertEqual(automatic(shelf(["Bread": 6, "Soups": 4]) + [recipe("Ham", "Picnic/Cold")]), [], "has sections of its own")
    }

    func testAutomaticDropsAGroupAnEarlierOneEmpties() {
        let both = (0..<4).map { Recipe(title: "Both \($0)", tags: ["Picnic", "Soups", "Bread"]) }
        let recipes = both + shelf(["Bread": 5, "Salads": 4, "Soups": 1, "": 3])
        let groups = automatic(recipes, ["Soups", "Bread", "Salads"])
        let sizes = ShelfSection.groups(recipes, under: groups, rest: "x").filter { $0.id != "others" }.map(\.recipes.count)
        XCTAssertGreaterThan(groups.count, 1)
        XCTAssertTrue(sizes.allSatisfy { $0 >= 3 }, "\(groups) \(sizes)")
    }
}
