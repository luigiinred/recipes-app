import XCTest
@testable import RecipeKit

final class DocumentStoreCacheTests: XCTestCase {
    private var root: URL!

    override func setUp() { root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString) }
    override func tearDown() { try? FileManager.default.removeItem(at: root) }

    func testListingAgainOnlyReadsFilesThatChanged() throws {
        let library = Library(root: root)
        let soup = try library.recipes.save(Recipe(title: "Soup"))
        try library.recipes.save(Recipe(title: "Toast"))
        XCTAssertEqual(try library.recipes.list().map(\.title), ["Soup", "Toast"])
        var read = 0
        _ = try library.recipes.list(found: { read += $0.count })
        XCTAssertEqual(read, 0)

        var edited = soup
        edited.title = "Stew"
        try library.recipes.save(edited)
        XCTAssertEqual(try library.recipes.list().map(\.title), ["Stew", "Toast"])
    }

    func testChangesMadeThroughAnotherLibraryAreSeen() throws {
        let library = Library(root: root), other = Library(root: root)
        let soup = try library.recipes.save(Recipe(title: "Soup"))
        XCTAssertEqual(try library.recipes.list().count, 1)

        var edited = soup
        edited.title = "Stew"
        try other.recipes.save(edited)
        XCTAssertEqual(try library.recipes.list().map(\.title), ["Stew"])
        try other.recipes.delete(edited)
        XCTAssertTrue(try library.recipes.list().isEmpty)
        try other.recipes.save(soup)
        XCTAssertEqual(try library.recipes.list().map(\.title), ["Soup"])
    }
}
