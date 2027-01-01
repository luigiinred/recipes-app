import XCTest
@testable import RecipeKit

final class ShareInboxTests: XCTestCase {
    private var root: URL!
    private var inbox: ShareInbox!
    private var library: Library!
    private let photo = Data("photo".utf8), step = Data("step".utf8)

    override func setUp() {
        root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        inbox = ShareInbox(directory: root.appendingPathComponent("Inbox"))
        library = Library(root: root.appendingPathComponent("Library"))
    }

    override func tearDown() {
        try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: library.recipes.directory.path)
        try? FileManager.default.removeItem(at: root)
    }

    private func stew(_ url: String = "https://example.com/stew") -> ImportResult {
        ImportResult(recipe: Recipe(title: "Stew", ingredients: ["water"], steps: ["Chop.", "Simmer."], sourceURL: url),
                     imageData: photo, stepImageData: [nil, step])
    }

    private func entries() -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: inbox.directory, includingPropertiesForKeys: nil)) ?? []
    }

    func testRecipeArrivesWithItsPhotosExactlyOnce() throws {
        let saved = try inbox.write { try $0.add(stew()) }
        XCTAssertEqual(inbox.recipes().map(\.id), [saved.id])

        inbox.empty(into: library)
        inbox.empty(into: library)

        let recipe = try XCTUnwrap(library.recipes.list().first)
        XCTAssertEqual(try library.recipes.list().count, 1)
        XCTAssertEqual(recipe.id, saved.id)
        XCTAssertEqual(library.images.data(for: recipe.id), photo)
        XCTAssertEqual(library.stepImages.data(for: try XCTUnwrap(recipe.stepImages[1])), step)
        XCTAssertTrue(entries().isEmpty)
    }

    func testFailedWriteLeavesNothingBehind() {
        XCTAssertThrowsError(try inbox.write { library in
            try library.add(stew())
            throw CocoaError(.fileWriteOutOfSpace)
        })
        XCTAssertTrue(entries().isEmpty)
    }

    func testDraftFromAnInterruptedShareIsIgnored() throws {
        try Library(root: inbox.directory.appendingPathComponent(".draft")).add(stew())
        inbox.empty(into: library)
        XCTAssertTrue(try library.recipes.list().isEmpty)
    }

    func testEntrySurvivesUntilTheLibraryHasIt() throws {
        try inbox.write { try $0.add(stew()) }
        try FileManager.default.createDirectory(at: library.recipes.directory, withIntermediateDirectories: true)
        try FileManager.default.setAttributes([.posixPermissions: 0o555], ofItemAtPath: library.recipes.directory.path)
        inbox.empty(into: library)
        XCTAssertEqual(entries().count, 1)

        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: library.recipes.directory.path)
        inbox.empty(into: library)
        XCTAssertEqual(try library.recipes.list().count, 1)
        XCTAssertTrue(entries().isEmpty)
    }

    func testAppKilledBeforeClearingTheEntryKeepsTheLibrarysCopy() throws {
        var saved = try inbox.write { try $0.add(stew()) }
        let spare = root.appendingPathComponent("spare")
        try FileManager.default.copyItem(at: inbox.directory, to: spare)
        inbox.empty(into: library)
        saved.title = "My stew"
        saved.updatedAt = Date()
        try library.recipes.save(saved)
        let edited = Date().addingTimeInterval(5)
        try stamp(saved.id, edited)

        try FileManager.default.removeItem(at: inbox.directory)
        try FileManager.default.moveItem(at: spare, to: inbox.directory)
        inbox.empty(into: library)

        XCTAssertEqual(try library.recipes.list().map(\.title), ["My stew"])
        XCTAssertTrue(entries().isEmpty)
    }

    private func stamp(_ id: UUID, _ date: Date) throws {
        var recipe = try XCTUnwrap(library.recipes.list().first { $0.id == id })
        recipe.updatedAt = date
        try RecipeCoding.makeEncoder().encode(recipe).write(to: library.recipes.fileURL(for: id))
    }

    func testAppKilledAfterThePhotosFinishesNextTime() throws {
        let saved = try inbox.write { try $0.add(stew()) }
        try library.images.save(photo, for: saved.id)
        inbox.empty(into: library)
        XCTAssertEqual(try library.recipes.list().map(\.id), [saved.id])
        XCTAssertNotNil(library.images.data(for: saved.id))
    }

    func testUpNextFromTheSheetCountsBeforeAndAfterTheAppTakesIt() throws {
        var saved = try inbox.write { try $0.add(stew()) }
        saved.wantToCook = true
        try inbox.write { try $0.recipes.save(saved) }
        XCTAssertEqual(inbox.recipes().map(\.wantToCook), [true])
        inbox.empty(into: library)
        XCTAssertEqual(try library.recipes.list().map(\.wantToCook), [true])
        XCTAssertNotNil(library.images.data(for: saved.id))

        saved.wantToCook = false
        saved.title = "Stale title"
        try inbox.write { try $0.recipes.save(saved) }
        inbox.empty(into: library)
        XCTAssertEqual(try library.recipes.list().map(\.wantToCook), [false])
        XCTAssertEqual(try library.recipes.list().map(\.title), ["Stew"])
        XCTAssertTrue(entries().isEmpty)
    }

    func testSamePageAgainJoinsTheLibrarysRecipe() throws {
        var mine = stew().recipe
        mine.notes = "Less salt"
        mine = try library.recipes.save(mine)
        var again = try inbox.write { try $0.add(stew()) }
        again.isFavorite = true
        try inbox.write { try $0.recipes.save(again) }
        inbox.empty(into: library)

        let recipe = try XCTUnwrap(library.recipes.list().first)
        XCTAssertEqual(try library.recipes.list().map(\.id), [mine.id])
        XCTAssertEqual(recipe.notes, "Less salt")
        XCTAssertTrue(recipe.isFavorite)
        XCTAssertEqual(library.images.data(for: mine.id), photo)
        XCTAssertTrue(entries().isEmpty)
    }

    func testSamePageKeepsThePhotoAlreadyInTheLibrary() throws {
        let mine = try library.recipes.save(stew().recipe)
        try library.images.save(Data("mine".utf8), for: mine.id)
        try inbox.write { try $0.add(stew()) }
        inbox.empty(into: library)
        XCTAssertEqual(library.images.data(for: mine.id), Data("mine".utf8))
    }

    func testSamePageWithDifferentWordsIsKeptAsItsOwnRecipe() throws {
        var mine = stew().recipe
        mine.ingredients = ["stock"]
        try library.recipes.save(mine)
        try inbox.write { try $0.add(stew()) }
        inbox.empty(into: library)
        XCTAssertEqual(try library.recipes.list().count, 2)
    }

    func testRecipeICloudHasNotDownloadedWaits() throws {
        let saved = try inbox.write { try $0.add(stew()) }
        try FileManager.default.createDirectory(at: library.recipes.directory, withIntermediateDirectories: true)
        try Data().write(to: library.recipes.directory.appendingPathComponent(".\(saved.id.uuidString.lowercased()).json.icloud"))
        inbox.empty(into: library)
        XCTAssertEqual(entries().count, 1)
    }

    func testUnreadableEntriesStayAndDontBlockOthers() throws {
        let broken = inbox.directory.appendingPathComponent("000-broken")
        let recipes = Library(root: broken).recipes.directory
        try FileManager.default.createDirectory(at: recipes, withIntermediateDirectories: true)
        try Data("{".utf8).write(to: recipes.appendingPathComponent("\(UUID().uuidString).json"))
        try inbox.write { try $0.add(stew()) }
        inbox.empty(into: library)
        XCTAssertEqual(try library.recipes.list().count, 1)
        XCTAssertEqual(entries().map(\.lastPathComponent), ["000-broken"])
    }

    func testNewRecipeGetsTheLibrarysTags() throws {
        try library.recipes.save(Recipe(title: "Minestrone", tags: ["Soup"]))
        try inbox.write { try $0.add(stew()) }
        inbox.empty(into: library)
        XCTAssertEqual(try library.recipes.list().first { $0.title == "Stew" }?.tags, ["Soup"])
    }

    func testFollowedSiteArrivesOnce() throws {
        try library.feeds.save(Feed(url: "https://a.example/feed", title: "A"))
        for name in ["a", "b"] { try inbox.write { try $0.feeds.save(Feed(url: "https://\(name).example/feed", title: name)) } }
        XCTAssertEqual(Set(inbox.feeds().map(\.title)), ["a", "b"])
        inbox.empty(into: library)
        XCTAssertEqual(Set(try library.feeds.list().map(\.title)), ["A", "b"])
        XCTAssertTrue(entries().isEmpty)
    }

    func testStrandedRecipesMoveToTheInbox() throws {
        let stranded = Library(root: root.appendingPathComponent("Extension"))
        let saved = try stranded.add(stew())
        try stranded.feeds.save(Feed(url: "https://a.example/feed", title: "A"))
        let broken = stranded.recipes.directory.appendingPathComponent("broken.json")
        try Data("{".utf8).write(to: broken)

        inbox.adopt(stranded)
        inbox.adopt(stranded)

        XCTAssertEqual(try FileManager.default.contentsOfDirectory(atPath: stranded.recipes.directory.path), ["broken.json"])
        XCTAssertTrue(stranded.images.stamps().isEmpty)
        XCTAssertTrue(stranded.stepImages.stamps().isEmpty)
        XCTAssertTrue(try stranded.feeds.list().isEmpty)
        inbox.empty(into: library)
        XCTAssertEqual(try library.recipes.list().map(\.id), [saved.id])
        XCTAssertEqual(library.images.data(for: saved.id), photo)
        XCTAssertEqual(library.stepImages.stamps().count, 1)
        XCTAssertEqual(try library.feeds.list().count, 1)
    }

    func testStrandedRecipeStaysWhenTheInboxCannotTakeIt() throws {
        let stranded = Library(root: root.appendingPathComponent("Extension"))
        try stranded.add(stew())
        try Data().write(to: inbox.directory)
        inbox.adopt(stranded)
        XCTAssertEqual(try stranded.recipes.list().count, 1)
        XCTAssertEqual(stranded.images.stamps().count, 1)
        XCTAssertEqual(stranded.stepImages.stamps().count, 1)
    }

    func testDestinationNeverFallsBackToTheExtensionsOwnFolder() throws {
        let local = root.appendingPathComponent("Extension")
        let iCloud = RecipeLocation.Resolved(root: library.root, isICloud: true)
        let none = RecipeLocation.Resolved(root: local, isICloud: false)
        XCTAssertEqual(ShareDestination(iCloud, localRoot: local, inbox: inbox)?.isInbox, false)
        XCTAssertEqual(ShareDestination(iCloud, localRoot: local, inbox: nil)?.isInbox, false)
        XCTAssertEqual(ShareDestination(none, localRoot: local, inbox: inbox)?.isInbox, true)
        XCTAssertNil(ShareDestination(none, localRoot: local, inbox: nil))

        let destination = try XCTUnwrap(ShareDestination(iCloud, localRoot: local, inbox: inbox))
        try destination.write { try $0.add(stew()) }
        XCTAssertEqual(destination.recipes().count, 1)
        XCTAssertEqual(try library.recipes.list().count, 1)
        XCTAssertTrue(entries().isEmpty)
    }
}
